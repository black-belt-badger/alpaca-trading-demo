{-# LANGUAGE CPP #-}
-- | Exact byte arguments. RTS option processing is disabled at link time.
module Main (main) where

import Check (paperCheck)
#ifdef OFFLINE_REPLAY
import Alpaca.Trading.Paper.Offline (replayOrderUpdates)
#endif
import Control.Exception
import qualified Data.ByteString as B
import Receipt
import System.Exit (exitFailure)
import System.IO (BufferMode(NoBuffering), hFlush, hSetBuffering, stdout)
import qualified System.Posix.Env.ByteString as Env
import qualified System.Posix.Signals as Signals
import Walkthrough (transcript)

-- | Only the sole opt-in token can enter credential handling.
main :: IO ()
main = do
  -- A buffered receipt can still fail when written to its destination.
  ok <- catch (run <* hFlush stdout) safeFailure
  if ok then pure () else exitFailure

safeFailure :: SomeException -> IO Bool
safeFailure e
  | Just (SomeAsyncException _) <- fromException e = throwIO e
  | otherwise = pure False

-- Default actions terminate even in a blocked write, without a shutdown
-- flush that could deliver cancelled output when the reader resumes.
terminateOn :: Signals.Signal -> IO ()
terminateOn sig = do
  _ <- Signals.installHandler sig Signals.Default Nothing
  Signals.unblockSignals (Signals.addSignal sig Signals.emptySignalSet)

run :: IO Bool
run = do
  terminateOn Signals.keyboardSignal
  hSetBuffering stdout NoBuffering
  args <- Env.getArgs
  case args of
    [] -> case transcript of
      Nothing -> pure False
      Just bytes -> B.putStr bytes >> pure True
#ifdef OFFLINE_REPLAY
    ["--offline-order-update-replay"] -> replayOrderUpdates >>= B.putStr >> pure True
#endif
    ["--paper-read-check"] -> do
      -- Keep the process alarm armed through validation, output and exit.
      let processSeconds = 270
          -- Reserve one second for a failure receipt if the journey runs out.
          journeyMicros = (processSeconds - 1) * 1000000
      terminateOn Signals.realTimeAlarm
      _ <- Signals.scheduleAlarm processSeconds
      receipt <- paperCheck journeyMicros
      if valid receipt
        then B.putStr (render receipt) >> pure (passed receipt)
        else pure False
    _ -> B.putStr "Invalid arguments. Run without arguments for offline replay.\n" >> pure False
