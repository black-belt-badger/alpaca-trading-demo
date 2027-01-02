-- | Independent wire expectations adapted from the Client's synthetic TLS tests.
module Peer (withPaperPeer) where

import PaperPeer
import qualified Data.ByteString.Char8 as B
import qualified Data.ByteString.Lazy as L
import Data.Text (Text)
import Data.Text.Encoding (encodeUtf8)
import qualified Network.TLS as TLS
import qualified Network.WebSockets as WS
import Network.WebSockets.Stream (makeStream)

auth, ack :: B.ByteString
auth = "{\"stream\":\"authorization\",\"data\":{\"action\":\"authenticate\",\"status\":\"authorized\"}}"
ack = "{\"stream\":\"listening\",\"data\":{\"streams\":[\"trade_updates\"]}}"
subscribe :: Peer -> B.ByteString -> (WS.Connection -> IO ()) -> IO ()
subscribe peer reply action = peer $ \ctx -> do
  let readBlock = do
        chunk <- TLS.recvData ctx
        pure (if B.null chunk then Nothing else Just chunk)
  stream <- makeStream readBlock (mapM_ (TLS.sendData ctx))
  pending <- WS.makePendingConnectionFromStream stream WS.defaultConnectionOptions
  let request = WS.pendingRequest pending
  check "paper path and host" (WS.requestPath request == "/stream" &&
    lookup "Host" (WS.requestHeaders request) == Just host)
  ws <- WS.acceptRequest pending
  WS.receiveData ws >>= check "auth" . (== ("{\"action\":\"auth\",\"key\":\"fixture-key\",\"secret\":\"fixture-secret\"}" :: B.ByteString))
  WS.sendBinaryData ws auth
  WS.receiveData ws >>= check "listen" . (== ("{\"action\":\"listen\",\"data\":{\"streams\":[\"trade_updates\"]}}" :: B.ByteString))
  WS.sendBinaryData ws reply
  action ws
oldId, newId :: Text
oldId = "00000000-0000-4000-8000-000000000002"
newId = "00000000-0000-4000-8000-000000000003"

snapshot :: Bool -> B.ByteString -> B.ByteString -> B.ByteString -> B.ByteString
snapshot child state qty sec =
  "{\"id\":\"" <> encodeUtf8 (if child then newId else oldId) <>
  "\",\"client_order_id\":\"" <> (if child then "fixture-next" else "fixture-submit") <>
  "\",\"symbol\":\"FIXTURE-A\",\"asset_class\":\"us_equity\",\"qty\":\"10\",\"limit_price\":\"" <>
  (if child then "11.25" else "10.00") <>
  "\",\"side\":\"buy\",\"type\":\"limit\",\"time_in_force\":\"day\",\"order_class\":\"simple\"," <>
  "\"extended_hours\":false,\"notional\":null,\"status\":\"" <> state <>
  "\",\"filled_qty\":\"" <> qty <> "\",\"filled_avg_price\":" <>
  (if qty == "0" then "null" else "\"9.75\"") <>
  ",\"updated_at\":\"2026-01-02T03:04:" <> sec <> "Z\"" <>
  (if child then ",\"replaces\":\"" <> encodeUtf8 oldId <> "\"" else "") <>
  (if state == "replaced" then ",\"replaced_by\":\"" <> encodeUtf8 newId <> "\"" else "") <> "}"

submitBody :: B.ByteString
submitBody = "{\"symbol\":\"FIXTURE-A\",\"qty\":\"10\",\"limit_price\":\"10.00\",\"side\":\"buy\",\"type\":\"limit\",\"time_in_force\":\"day\",\"order_class\":\"simple\",\"extended_hours\":false,\"client_order_id\":\"fixture-submit\"}"
post :: B.ByteString
post = "POST /v2/orders" <> common <> "Content-Type: application/json\r\nContent-Length: " <>
  B.pack (show (B.length submitBody)) <> "\r\n\r\n" <> submitBody
-- The first socket closes without a close frame. While the second is open
-- the Client must read the cumulative order over a separate HTTPS connection.
script :: Peer -> IO ()
script peer = do
  let route verb uid = verb <> " /v2/orders/" <> encodeUtf8 uid <> common
      patchBody = "{\"limit_price\":\"11.25\",\"client_order_id\":\"fixture-next\"}"
      patch = route "PATCH" oldId <> "Content-Type: application/json\r\nContent-Length: " <>
        B.pack (show (B.length patchBody)) <> "\r\n\r\n" <> patchBody
      step wanted bytes = peer $ \ctx -> do
        expect ctx wanted
        TLS.sendData ctx (L.fromStrict bytes)
      get uid payload = step (route "GET" uid <> "\r\n") (respond "200" payload)
      original = snapshot False "new" "0" "01"
      partial = snapshot True "partially_filled" "2" "05"
      missed = snapshot True "partially_filled" "3" "06"
      event = "{\"stream\":\"trade_updates\",\"data\":{\"event\":\"partial_fill\",\"order\":" <>
        partial <> ",\"timestamp\":\"2026-01-02T03:04:05Z\",\"qty\":\"2\",\"price\":\"9.75\"}}"
  step post (respond "200" original)
  get oldId original
  step patch (respond "200" (snapshot True "accepted" "0" "02"))
  get oldId (snapshot False "replaced" "0" "03")
  get newId (snapshot True "new" "0" "04")
  subscribe peer ack (\ws -> WS.sendBinaryData ws event)
  subscribe peer ack (\_ -> get newId missed)
  get newId missed
  step (route "DELETE" newId <> "\r\n") "HTTP/1.1 204 No Content\r\n\r\n"
  get newId (snapshot True "pending_cancel" "3" "07")
  get newId (snapshot True "canceled" "4" "08")

withPaperPeer :: IO a -> IO a
withPaperPeer = withPeer script
