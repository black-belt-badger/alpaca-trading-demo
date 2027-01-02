module Main (main) where

import Control.Concurrent (myThreadId, throwTo)
import Control.Exception (AsyncException(UserInterrupt), bracket)
import qualified Data.ByteString as Bytes
import System.Environment (getArgs)
import System.Exit (die, exitWith)
import System.IO (hSetBinaryMode, stderr, stdout)
import System.Posix.Signals (Handler(CatchOnce), installHandler, sigINT, sigTERM)
import System.Process (proc)
import Verification.Process.Interactive (communicate, withChild)

main :: IO ()
main = do
  args <- getArgs
  case args of
    [binary] -> do
      owner <- myThreadId
      let interrupt = CatchOnce (throwTo owner UserInterrupt)
          handle signal = bracket (installHandler signal interrupt Nothing)
                                  (\previous -> installHandler signal previous Nothing)
      (status, (out, err)) <- handle sigINT $ \_ -> handle sigTERM $ \_ ->
        -- Keep a bound around the Demo's own 270-second deadline.
        withChild (275 * 1000000) (proc binary ["--paper-read-check"])
          (\pipes -> communicate pipes Bytes.empty)
      hSetBinaryMode stdout True
      hSetBinaryMode stderr True
      Bytes.hPut stdout out
      Bytes.hPut stderr err
      exitWith status
    _ -> die "usage: supervise-paper-read INSTALLED-DEMO"
