-- | Ordered coverage with no place for targets, identifiers or payloads.
module Receipt
  ( Row(..), rows, Result(..), Problem(..), Receipt, valid, passed, render ) where

import Alpaca.Trading.Paper (PaperError)
import Alpaca.Trading.Read (Failure)
import Data.ByteString (ByteString)
import qualified Data.Text as T
import Data.Text.Encoding (encodeUtf8)

-- | In protocol order. The last three depend on existing data.
data Row
  = Account     -- ^ Account snapshot.
  | Clock       -- ^ US session.
  | Assets      -- ^ Active US equities.
  | Asset       -- ^ First directory entry by UUID.
  | Positions   -- ^ Open holdings.
  | Orders      -- ^ One order, any status.
  | Position    -- ^ First holding by asset UUID.
  | Order       -- ^ First order by UUID.
  | ClientOrder -- ^ First order by client reference.
  deriving (Bounded, Enum, Eq, Ord)

-- | The complete checklist.
rows :: [Row]
rows = [minBound .. maxBound]

number :: Row -> Int
number row = case row of
  Account -> 6
  Clock -> 15
  Assets -> 12
  Asset -> 13
  Positions -> 28
  Orders -> 21
  Position -> 30
  Order -> 24
  ClientOrder -> 26

-- | Closed vocabulary of safe stop reasons.
data Problem
  = Credentials       -- ^ Missing or invalid paper pair.
  | Validation        -- ^ Rejected request input.
  | NoAsset           -- ^ No mandatory lookup available.
  | Identity          -- ^ Lookup confirmation missing or inconsistent.
  | Exhausted         -- ^ Known zero requests remaining.
  | Deadline          -- ^ Overall time budget expired.
  | Internal          -- ^ Unexpected synchronous fault.
  | Client PaperError -- ^ Client failure with status when known.
  | Http Int Failure  -- ^ Final status and API category.
  deriving (Eq, Show)

-- | A failed attempt counts even when delivery to the server is unknown.
data Result
  = Verified        -- ^ Validated success.
  | Skipped         -- ^ Optional lookup with no source key.
  | Unattempted     -- ^ Earlier row stopped the check.
  | Blocked Problem -- ^ Local refusal before dispatch.
  | Failed Problem  -- ^ Attempt without verified success.
  deriving Eq

-- | One result per row. No deduplication.
type Receipt = [(Row, Result)]

-- | Require exact identities and order, legal skips and a terminal stop.
valid :: Receipt -> Bool
valid entries = map fst entries == rows && go entries
  where
    go [] = True
    go ((r,result):rest) = case result of
      Verified -> go rest
      Skipped -> r >= Position && go rest
      Unattempted -> False
      _ -> all ((== Unattempted) . snd) rest

-- | A partial pass still requires explicit maintainer review of skips.
passed :: Receipt -> Bool
passed entries = valid entries && all success entries
  where success (_,r) = r == Verified || r == Skipped

-- | Encode a locale-independent receipt. Count calls, never infer deliveries.
render :: Receipt -> ByteString
render entries = encodeUtf8 . T.pack . unlines $
  ["paper"] ++ [show (number r) ++ " " ++ label result | (r,result) <- entries]
  ++ ["requests " ++ show (length (filter (attempt . snd) entries))]
  where
    label Verified = "200 verified"
    label Skipped = "unverified · no existing identifier"
    label Unattempted = "unattempted"
    label (Blocked reason) = "blocked " ++ show reason
    label (Failed reason) = "failed " ++ show reason
    attempt Verified = True
    attempt (Failed _) = True
    attempt _ = False
