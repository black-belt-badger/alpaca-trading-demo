-- | Pure coverage checks and cancellation probes. No credentials or sockets.
module Main (main) where

import Check (bounded, finish, start)
import Control.Concurrent (threadDelay)
import Control.Exception (AsyncException(ThreadKilled), throwIO, try)
import Control.Monad (forM_, unless)
import Control.Monad.IO.Class (liftIO)
import qualified Data.ByteString as B
import Receipt
import Walkthrough (transcript)

check :: String -> Bool -> IO ()
check label ok = unless ok (fail label)

receipts :: IO ()
receipts = do
  let full = zip rows (repeat Verified)
      options = sequence (replicate 3 [Verified,Skipped])
  forM_ options $ \tailRows ->
    check "conditional coverage" (passed (zip rows (replicate 6 Verified ++ tailRows)))
  forM_ [0..8] $ \i -> do
    let before = take i full
        after = drop (i+1) full
        at result = before ++ [(rows !! i,result)] ++ after
        failed = before ++ [(rows !! i,Failed Exhausted)] ++ zip (drop (i+1) rows) (repeat Unattempted)
    check "early stop" (valid failed && not (passed failed))
    check "missing" (not (valid (before ++ after)))
    check "duplicate" (not (valid (before ++ [full !! (mod (i+1) 9)] ++ after)))
    check "mandatory" (valid (at Skipped) == (i >= 6))
    check "false stop" (not (valid (at Unattempted)))
    check "post failure" (valid (at (Failed Internal)) == (i == 8))
  check "swapped" (not (valid (reverse full)))
  check "extra" (not (valid (full ++ take 1 full)))
  putStrLn "PASS ordered receipts, mutations and stops"

deadlines :: IO ()
deadlines = do
  during <- bounded 50000 $ \ref -> liftIO $ do
    start ref Account
    finish ref Account Verified
    start ref Clock
    threadDelay 2000000
  check "deadline" (valid during && map snd during == Verified : Failed Deadline : replicate 7 Unattempted)
  before <- bounded 50000 $ \_ -> liftIO (threadDelay 2000000)
  check "preparation" (valid before && take 1 before == [(Account,Blocked Deadline)])
  fault <- bounded 1000000 $ \ref -> liftIO $ do
    start ref Account
    fail "NEVER-PRINT-EXCEPTION"
  check "safe exception" (valid fault && take 1 fault == [(Account,Failed Internal)]
    && not (B.isInfixOf "NEVER-PRINT" (render fault)))
  duplicate <- bounded 1000000 $ \ref -> liftIO (start ref Account >> start ref Account)
  check "repeat refused" (take 1 duplicate == [(Account,Failed Internal)])
  overrun <- bounded 50000 $ \ref -> liftIO $ do
    forM_ rows $ \row -> start ref row >> finish ref row Verified
    threadDelay 2000000
  check "late timeout" (valid overrun && drop 8 overrun == [(ClientOrder,Failed Deadline)])
  cancelled <- try (bounded 1000000 $ \_ -> liftIO (throwIO ThreadKilled))
  check "propagate" (cancelled == Left ThreadKilled)
  putStrLn "PASS total budget, attempt guard, exception handling and cancellation"

main :: IO ()
main = do
  golden <- B.readFile "offline.txt"
  check "offline transcript" (transcript == Just golden)
  receipts
  deadlines
