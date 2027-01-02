{-# LANGUAGE CApiFFI #-}
{-# LANGUAGE OverloadedStrings #-}

-- The archive replay runs this Linux harness against the installed Demo.
module Main (main) where

import Control.Concurrent (threadDelay)
import Control.Exception (IOException, bracket, catch, mask_, onException)
import Control.Monad (forM_, unless, void, when)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Char8 as Bytes
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Foreign.C.Error (throwErrnoIfMinus1)
import Foreign.C.String (CString)
import Foreign.C.Types (CInt(..))
import Foreign.Marshal.Alloc (alloca)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Storable (peek)
import GHC.Clock (getMonotonicTimeNSec)
import qualified GHC.Foreign as Foreign
import GHC.IO.Encoding (getFileSystemEncoding)
import System.Directory (getTemporaryDirectory, listDirectory, removePathForcibly, setCurrentDirectory)
import System.Environment (getArgs, getExecutablePath)
import System.Exit (ExitCode(..), die)
import System.FilePath ((</>))
import System.IO (hClose)
import System.IO.Error (ioeSetErrorString)
import qualified System.Posix.IO as IO
import qualified System.Posix.IO.ByteString as RawIO
import qualified System.Posix.Process.ByteString as Process
import qualified System.Posix.Signals as Signals
import System.Posix.Temp (mkdtemp)
import System.Posix.Types (Fd(..), ProcessID)

foreign import capi "fcntl.h value F_GETPIPE_SZ" pipeSizeCommand :: CInt
foreign import capi "fcntl.h fcntl" fcntl :: CInt -> CInt -> IO CInt
foreign import capi "sys/socket.h value AF_INET" afInet :: CInt
foreign import capi "sys/socket.h value SOCK_STREAM" sockStream :: CInt

foreign import ccall unsafe "socket" socket :: CInt -> CInt -> CInt -> IO CInt
foreign import ccall unsafe "getaddrinfo" getAddrInfo :: CString -> CString -> Ptr () -> Ptr (Ptr ()) -> IO CInt
foreign import ccall unsafe "freeaddrinfo" freeAddrInfo :: Ptr () -> IO ()

type Env = [(BS.ByteString, BS.ByteString)]

data Harness = Harness
  { binary :: BS.ByteString
  , preload :: Env
  , empty :: FilePath
  , capture :: FilePath
  }

data Child = Child ProcessID (IORef (Maybe Process.ProcessStatus))

flag, key, secret, bad, blocked :: BS.ByteString
flag = "--paper-read-check"
key = "ALPACA_PAPER_KEY_ID"
secret = "ALPACA_PAPER_SECRET_KEY"
bad = "Invalid arguments. Run without arguments for offline replay.\n"
blocked = "paper\n6 blocked Credentials\n"
       <> BS.concat [n <> " unattempted\n" | n <- ["15","12","13","28","21","30","24","26"]]
       <> "requests 0\n"

dummy :: Env
dummy = [(key, "sample+private"), (secret, "hidden%test"), ("GHCRTS", "secret-option")]

main :: IO ()
main = getArgs >>= \args -> case args of
  ["--probe-socket"] -> IO.closeFd . Fd =<< throwErrnoIfMinus1 "socket" (socket afInet sockStream 0)
  ["--probe-resolver"] ->
    BS.useAsCString "127.0.0.1" $ \host ->
      BS.useAsCString "443" $ \service ->
        alloca $ \result -> do
          status <- getAddrInfo host service nullPtr result
          require (status == 0) "numeric resolver probe failed"
          freeAddrInfo =<< peek result
  [installed, golden, sentinel] -> do
    tmp <- getTemporaryDirectory
    transcript <- BS.readFile golden
    target <- pathBytes installed
    guard <- pathBytes sentinel
    self <- getExecutablePath >>= pathBytes
    bracket (mkdtemp (tmp </> "demo-offline.XXXXXX")) removePathForcibly $ \scratch ->
      bracket (mkdtemp (scratch </> "empty.XXXXXX")) removePathForcibly $ \directory ->
        verify (Harness target [("LD_PRELOAD", guard)] directory scratch) self transcript
  _ -> die "Usage: offline-check INSTALLED_DEMO GOLDEN SENTINEL"

pathBytes :: FilePath -> IO BS.ByteString
pathBytes path = do
  encoding <- getFileSystemEncoding
  Foreign.withCString encoding path BS.packCString

verify :: Harness -> BS.ByteString -> BS.ByteString -> IO ()
verify harness self transcript = do
  let guarded env = preload harness ++ env
      check args env status output =
        checkCapture harness (binary harness) args env status output
  check [flag] (guarded dummy) (failure 81) ""
  forM_ [(82, "--probe-socket"), (83, "--probe-resolver")] $ \(code, probe) ->
    checkCapture harness self [probe] (guarded []) (failure code) ""
  forM_ [[], dummy] $ \env ->
    forM_ [guarded env, env] $ \childEnv -> check [] childEnv success transcript
  withFd "/dev/full" IO.WriteOnly $ \full ->
    checkOutput harness [] (guarded dummy) (Just full)
  bracket brokenPipe IO.closeFd $ \writer ->
    checkOutput harness [] (guarded dummy) (Just writer)
  putStrLn "PASS offline output failures on full device and closed pipe"
  forM_ [[], ["--paper"], [flag, "private"], [flag]] $ \args -> do
    checkOutput harness args (guarded dummy) Nothing
    withFd "/dev/null" IO.ReadOnly $ \readonly ->
      checkOutput harness args (guarded dummy) (Just readonly)
    interruptOutput harness args
  putStrLn "PASS closed and read-only stdout, SIGINT on full pipes in all modes"
  forM_ [[""], ["--paper"], ["--offline-market-clock"], ["--help"], ["--"], ["--", flag], [flag, flag],
         [flag <> "=secret"], ["--key", "private"], [flag, "private"], ["url", flag],
         [flag, "+RTS", "-RTS"], ["--RTS", flag], ["+RTS", "hidden"], [BS.singleton 255]] $ \args ->
    check args (guarded dummy) (failure 1) bad
  forM_ [key, secret] $ \name ->
    forM_ [Nothing, Just "", Just " ", Just "hidden text", Just "\t", Just "a\nb",
           Just "a\x7f", Just (BS.pack [197,145]), Just (BS.singleton 255)] $ \value -> do
      let fallback = [("APCA_API_KEY_ID", "fallback"), ("APCA_API_SECRET_KEY", "poison")]
          env = maybe [] (\bytes -> [(name, bytes)]) value ++ filter ((/= name) . fst) dummy ++ fallback
      check [flag] env (failure 1) blocked
  check [flag] [] (failure 1) blocked
  entries <- listDirectory (empty harness)
  require (null entries) "unexpected output file"
  putStrLn "PASS installed transcript, active key and network sentinels, exact arguments and credentials"

success :: Process.ProcessStatus
success = Process.Exited ExitSuccess

failure :: Int -> Process.ProcessStatus
failure = Process.Exited . ExitFailure

checkCapture :: Harness -> BS.ByteString -> [BS.ByteString] -> Env -> Process.ProcessStatus -> BS.ByteString -> IO ()
checkCapture harness target args env expected output = do
  let path = capture harness </> "stdout"
  status <- withCapture path $ \fd ->
    runChild harness target args env (Just fd) (waitChild 5)
  actual <- BS.readFile path
  require (status == expected && actual == output) ("installed CLI mismatch, status " ++ show status)

checkOutput :: Harness -> [BS.ByteString] -> Env -> Maybe Fd -> IO ()
checkOutput harness args env fd = do
  status <- runChild harness (binary harness) args env fd (waitChild 5)
  require (status == failure 1) ("stdout failure returned " ++ show status)

interruptOutput :: Harness -> [BS.ByteString] -> IO ()
interruptOutput harness args = withPipe $ \reader writer@(Fd fd) -> do
  size <- fromIntegral <$> throwErrnoIfMinus1 "F_GETPIPE_SZ" (fcntl fd pipeSizeCommand)
  let filler = BS.replicate size 120
  written <- RawIO.fdWrite writer filler
  require (fromIntegral written == size) "could not fill stdout pipe"
  runChild harness (binary harness) args [] (Just writer) $ \child@(Child pid _) -> do
    threadDelay 500000
    status <- pollChild child
    require (status == Nothing) "expected blocked stdout"
    Signals.signalProcess Signals.keyboardSignal pid
    stopped <- waitChild 3 child
    case stopped of
      Process.Terminated sig _ | sig == Signals.keyboardSignal -> pure ()
      _ -> die ("failed to interrupt blocked stdout, status " ++ show stopped)
  -- The pipe remained full until after the child exited. Read exactly the
  -- prefilled capacity while retaining the parent's writer.
  stored <- bracket (IO.dup reader >>= IO.fdToHandle) hClose (`BS.hGet` size)
  require (stored == filler) "unexpected output after cancellation"

withFd :: FilePath -> IO.OpenMode -> (Fd -> IO a) -> IO a
withFd path mode = bracket (IO.openFd path mode IO.defaultFileFlags { IO.cloexec = True }) IO.closeFd

withCapture :: FilePath -> (Fd -> IO a) -> IO a
withCapture path = bracket (IO.openFd path IO.WriteOnly flags) IO.closeFd
  where flags = IO.defaultFileFlags { IO.creat = Just 0o600, IO.trunc = True, IO.cloexec = True }

brokenPipe :: IO Fd
brokenPipe = do
  (reader, writer) <- IO.createPipe
  (IO.closeFd reader >> IO.setFdOption writer IO.CloseOnExec True)
    `onException` IO.closeFd writer
  pure writer

withPipe :: (Fd -> Fd -> IO a) -> IO a
withPipe action = bracket IO.createPipe close $ \(reader, writer) -> do
  forM_ [reader, writer] $ \fd -> IO.setFdOption fd IO.CloseOnExec True
  action reader writer
  where close (reader, writer) = IO.closeFd reader >> IO.closeFd writer

runChild :: Harness -> BS.ByteString -> [BS.ByteString] -> Env -> Maybe Fd -> (Child -> IO a) -> IO a
runChild harness target args env output action = do
  let stderrPath = capture harness </> "stderr"
  result <- withCapture stderrPath $ \err -> bracket (start err) stopChild action
  errBytes <- BS.readFile stderrPath
  require (BS.null errBytes) "unexpected installed CLI stderr"
  pure result
  where
    start err = do
      status <- newIORef Nothing
      pid <- Process.forkProcess $
        (do
          setCurrentDirectory (empty harness)
          void (IO.dupTo err IO.stdError)
          maybe (IO.closeFd IO.stdOutput) (\fd -> void (IO.dupTo fd IO.stdOutput)) output
          Process.executeFile target False args (Just env))
        `catch` execFailed
      pure (Child pid status)
    execFailed :: IOException -> IO ()
    execFailed err = do
      void (RawIO.fdWrite IO.stdError (Bytes.pack (show (ioeSetErrorString err "child setup or exec failed"))))
      Process.exitImmediately (ExitFailure 127)

pollChild :: Child -> IO (Maybe Process.ProcessStatus)
pollChild (Child pid saved) = mask_ $ do
  cached <- readIORef saved
  case cached of
    Just _ -> pure cached
    Nothing -> do
      status <- Process.getProcessStatus False False pid
      writeIORef saved status
      pure status

waitChild :: Int -> Child -> IO Process.ProcessStatus
waitChild seconds child = do
  start <- getMonotonicTimeNSec
  let deadline = start + fromIntegral seconds * 1000000000
      loop = do
        status <- pollChild child
        case status of
          Just result -> pure result
          Nothing -> do
            now <- getMonotonicTimeNSec
            require (now < deadline) "installed child timed out"
            threadDelay 10000
            loop
  loop

stopChild :: Child -> IO ()
stopChild child@(Child pid _) = do
  status <- pollChild child
  when (status == Nothing) $ do
    Signals.signalProcess Signals.killProcess pid
    void (waitChild 3 child)

require :: Bool -> String -> IO ()
require ok message = unless ok (die message)
