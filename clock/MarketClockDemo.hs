-- | One multi-market GET through the installed paper Client and a local TLS peer.
module MarketClockDemo (rehearse) where

import Alpaca.Trading.Clock
import Alpaca.Trading.Paper
import Alpaca.Trading.Read (Outcome(..), Token(..))
import qualified Data.ByteString as B
import qualified Data.ByteString.Lazy as L
import qualified Data.Text as T
import Data.Text.Encoding (encodeUtf8)
import qualified Network.TLS as TLS
import PaperPeer
import System.Timeout (timeout)

rehearse :: IO B.ByteString
rehearse = timeout 30000000 (withPeer clockPeer readClocks) >>= maybe (fail "clock deadline") pure

readClocks :: IO B.ByteString
readClocks = do
  keys <- either (const (fail "fixture credentials")) pure (paperCredentials "fixture-key" "fixture-secret")
  request <- either (const (fail "fixture filters")) pure $
    marketClocks ["XNYS","XNAS"] (Just "2032-03-04T10:00:00-05:00")
  Right (Success _ clocks) <- readPaper keys request
  pure . encodeUtf8 . T.unlines $ "Synthetic paper market clocks" : map render clocks
  where
    render clockEntry = T.intercalate " | "
      [marketAcronym (clockMarket clockEntry), phase (marketPhase clockEntry),
       "next close " <> clockTimestampText (marketCloseNext clockEntry)]
    phase (Known name) = name
    phase (Unknown name) = "unknown (" <> name <> ")"

clockPeer :: Peer -> IO ()
clockPeer peer = peer $ \ctx -> do
  expect ctx ("GET /v3/clock?markets=XNYS,XNAS&time=2032-03-04T10%3A00%3A00-05%3A00" <> common <> "\r\n")
  let entry venue state close = "{\"market\":{\"acronym\":\"" <> venue <>
        "\",\"name\":\"Synthetic venue\",\"timezone\":\"America/New_York\"}," <>
        "\"timestamp\":\"2032-03-04T15:00:00Z\",\"is_market_day\":true," <>
        "\"next_market_open\":\"2032-03-05T14:30:00Z\",\"next_market_close\":\"" <> close <>
        "\",\"phase\":\"" <> state <> "\",\"phase_until\":\"" <> close <> "\"}"
      body = "{\"clocks\":[" <> entry "XNAS" "core" "2032-03-04T21:00:00Z" <> "," <>
        entry "XNYS" "special_session" "2032-03-04T18:00:00Z" <> "]}"
  TLS.sendData ctx (L.fromStrict (respond "200" body))
  TLS.recvData ctx >>= check "unexpected data after the clock GET" . B.null
