{-# LANGUAGE OverloadedStrings #-}
-- | Pure, self-contained replay. No files, environment or transport.
module Walkthrough (transcript) where

import Alpaca.Trading.Account
import Alpaca.Trading.Assets
import Alpaca.Trading.Clock
import Alpaca.Trading.Decimal
import Alpaca.Trading.Orders
import Alpaca.Trading.Positions
import Alpaca.Trading.Read
import Control.Monad (guard)
import Data.ByteString (ByteString)
import qualified Data.ByteString.Char8 as B
import Data.Text (Text)

build :: Either Validation a -> Maybe a
build = either (const Nothing) Just

example :: Text -> TradingRead a -> ByteString -> (a -> Bool) -> ByteString -> Maybe ByteString
example uri request body matches label = do
  guard (method request == "GET" && target request == "/v2/" <> uri)
  Success _ value <- pure (decodeResponse request 200 [] body)
  guard (matches value)
  pure ("synthetic | " <> label)

-- | Emit a line only for a matching target, typed result and projection.
-- A changed contract that breaks any example fails the entire walkthrough.
transcript :: Maybe ByteString
transcript = do
  let instrumentId = "da000000-1111-4222-8333-000000000001"
      ticketId = "bb000000-1111-4222-8333-000000000002"
      one body = "[" <> body <> "]"
  directory <- build (assets noAssetFilters{filterStatus=Just "active",filterClass=Just "us_equity"})
  detail <- build (asset instrumentId)
  holding <- build (position instrumentId)
  page <- build (orders noOrderFilters{status=Just "all",limit=Just 1})
  numbered <- build (order ticketId Nothing)
  tagged <- build (orderByClientId "local+note")
  results <- sequence
    [ example "account" account
        "{\"id\":\"ac000000-1111-4222-8333-000000000003\",\"status\":\"ACTIVE\",\"account_number\":null}"
        (\a -> accountNumber a == ExplicitNull && accountStatus a == Known "ACTIVE")
        "account | active, null account number"
    , example "clock" clock
        "{\"timestamp\":\"2036-06-02T03:04:05.123456789Z\",\"is_open\":false,\
        \\"next_open\":\"2036-06-02T13:30:00Z\",\"next_close\":\"2036-06-02T20:00:00Z\"}"
        (not . isOpen) "US clock | closed"
    , example "assets?status=active&asset_class=us_equity" directory (one instrument)
        ((== [instrumentId]) . map assetId) "assets | one active equity"
    , example ("assets/" <> instrumentId) detail instrument
        (\a -> assetSymbol a == "ZZ.D" && not (tradable a)) "asset | ZZ.D, not tradable"
    , example "positions" positions "[]" null "positions | empty"
    , example ("positions/" <> instrumentId) holding owned
        ((== "2.500") . decimalText . positionQty) "position | quantity 2.500"
    , example "orders?status=all&limit=1" page (one ticket)
        ((== [Just ticketId]) . map orderId) "orders | one order"
    , example ("orders/" <> ticketId) numbered ticket
        (\o -> notional o == Nothing && orderType o == Known "limit") "order | limit, null notional"
    , example "orders:by_client_order_id?client_order_id=local%2Bnote" tagged ticket
        ((== Just (Unknown "future")) . orderStatus) "order by client ID | unknown status retained"
    ]
  Failure 403 Forbidden _ <- pure (decodeResponse account 403 [] "{}")
  Failure 200 MalformedSuccess _ <- pure (decodeResponse clock 200 [] "{}")
  Left InvalidLimit <- pure (orders noOrderFilters{limit=Just 0})
  pure (B.unlines (results ++
    [ "synthetic failure | 403 Forbidden"
    , "synthetic failure | 200 MalformedSuccess"
    , "synthetic failure | InvalidLimit before dispatch"
    , "Offline replay complete | 9 reads, 3 expected failures, 0 requests" ]))

instrument, owned, ticket :: ByteString
instrument = "{\"id\":\"da000000-1111-4222-8333-000000000001\",\"symbol\":\"ZZ.D\",\
  \\"name\":\"Fictional D\",\"class\":\"us_equity\",\"status\":\"active\",\"exchange\":\"NYSE\",\
  \\"tradable\":false,\"marginable\":true,\"shortable\":false,\"fractionable\":true}"
owned = "{\"asset_id\":\"da000000-1111-4222-8333-000000000001\",\"symbol\":\"ZZ.D\",\
  \\"asset_class\":\"us_equity\",\"exchange\":\"NYSE\",\"asset_marginable\":true,\"side\":\"long\",\
  \\"qty\":\"2.500\",\"avg_entry_price\":\"4\",\"cost_basis\":\"10\",\"current_price\":\"2\",\
  \\"lastday_price\":\"2\",\"market_value\":\"5\",\"change_today\":\"0\",\"unrealized_pl\":\"-5\",\
  \\"unrealized_plpc\":\"-0.5\",\"unrealized_intraday_pl\":\"0\",\"unrealized_intraday_plpc\":\"0\"}"
ticket = "{\"id\":\"bb000000-1111-4222-8333-000000000002\",\"client_order_id\":\"local+note\",\
  \\"notional\":null,\"type\":\"limit\",\"time_in_force\":\"day\",\"status\":\"future\"}"
