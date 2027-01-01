-- | Installed caller. The local peer checks the wire independently of these
-- public Client results. Print only after both sides finish successfully.
module Lifecycle (rehearse) where

import Alpaca.Trading.Decimal (decimalText)
import Alpaca.Trading.OrderLifecycle
import Alpaca.Trading.Paper (paperCredentials)
import Alpaca.Trading.Paper.Stream
import Alpaca.Trading.Paper.Submit
import Alpaca.Trading.Read (Presence(Present))
import Alpaca.Trading.TradeUpdates (Snapshot(..))
import Control.Monad (unless)
import qualified Data.ByteString.Char8 as B
import Data.IORef
import Data.Text (Text)
import Peer (withPaperPeer)
import System.Timeout (timeout)

rehearse :: IO B.ByteString
rehearse = timeout 30000000 (withPaperPeer journey) >>= maybe (fail "deadline") pure

check :: String -> Bool -> IO ()
check label ok = unless ok (fail label)

partial :: Text -> Snapshot -> Bool
partial qty snap = snapshotStatus snap == "partially_filled" &&
  decimalText (snapshotQuantity snap) == qty &&
  case snapshotAverage snap of
    Present avg -> decimalText avg == "9.75"
    _ -> False

journey :: IO B.ByteString
journey = do
  let terms = Terms "FIXTURE-A" 10 1000
      oldId = "00000000-0000-4000-8000-000000000002"
      newId = "00000000-0000-4000-8000-000000000003"
      price = 1125
      require label = maybe (fail label) pure
      confirm target uid state qty =
        let obs = trackedObservation target
        in check "order observation" (trackedId target == uid &&
           observedStatus obs == state && cumulativeFill obs == qty &&
           (qty == 0 || fillAverage obs == Just (Just "9.75")))
  keys <- either (const (fail "fixture")) pure (paperCredentials "fixture-key" "fixture-secret")
  buy <- either (fail . show) pure (prepareDayLimitBuy (SubmitLimit "fixture-submit" terms))
  Observed FromSubmission uid submitted <- submitPaper keys buy
  check "submission" (uid == oldId && observedStatus submitted == New && cumulativeFill submitted == 0)
  target <- trackPaper keys buy uid >>= require "original"
  confirm target oldId New 0
  check "initial read" (trackedObservation target == submitted)
  change <- either (fail . show) pure (prepareReplacement target "fixture-next" price)
  (receipt,pair) <- replacePaper keys change
  (result,prior,child) <- require "pair" pair
  check "replacement" (receipt == ReplaceAcknowledged oldId newId &&
    result == ReplacementObserved oldId newId)
  confirm prior oldId Replaced 0
  confirm child newId New 0

  updates <- newIORef []
  RecoveredSnapshotOnly recovered <- watchPaperOrder keys (trackedId child) $ \snap -> do
    modifyIORef' updates (snap :)
    pure Continue
  [seen] <- readIORef updates
  check "gap" (partial "2" seen && partial "3" recovered &&
    orderTime (trackedObservation child) < snapshotTime seen && snapshotTime seen < snapshotTime recovered)

  -- The stream snapshot lacks the lineage required for a write. Re-read
  -- the tracked successor and require agreement before attempting DELETE.
  current <- refreshCancellationPaper keys child >>= require "refresh"
  confirm current newId PartiallyFilled 3
  check "reconciled" (cancelEligible current && orderTime (trackedObservation current) == snapshotTime recovered)
  let open = shares terms - cumulativeFill (trackedObservation current)
  (sent,settled,final) <- cancelPaper keys current
  check "cancellation" (sent == CancelAcknowledged newId && settled == CancelObserved 4)
  confirm final newId Canceled 4
  let terminal = trackedObservation final
      position = cumulativeFill (trackedObservation prior) + cumulativeFill terminal
      unfilled = shares terms - position
  check "terminal pair" (not (cancelEligible prior || cancelEligible final) &&
    orderTime terminal > snapshotTime recovered && open == 7 && unfilled == 6)
  pure . B.pack . unlines $
    [ "Synthetic paper order | 10 FIXTURE-A at 1000 cents | new"
    , "Original replaced with 0 filled | successor at 1125 cents"
    , "Stream partial 2 | disconnect | resubscribe | REST cumulative 3 | execution history incomplete"
    , "Before cancel | open " ++ show open ++ " shares | limit exposure " ++ show (open * price) ++ " cents"
    , "Successor canceled | cumulative " ++ show (cumulativeFill terminal) ++ " | unfilled " ++ show unfilled
    , "Open orders 0 | outstanding limit exposure 0 cents | position +" ++ show position ++ " shares at 975 cents average"
    ]
