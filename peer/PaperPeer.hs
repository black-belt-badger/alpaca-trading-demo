-- | Local TLS fixture shared by the installed walkthroughs.
module PaperPeer (Peer, withPeer, host, common, expect, respond, check) where
import Control.Concurrent.Async (concurrently)
import Control.Exception (bracket)
import Control.Monad (unless)
import qualified Data.ByteString.Char8 as B
import qualified Network.Socket as S
import qualified Network.TLS as TLS
import System.Timeout (timeout)

checkIsolation :: IO ()
checkIsolation = do
  devices <- drop 2 . lines <$> readFile "/proc/net/dev"
  check "loopback only" (map (take 1 . words) devices == [["lo:"]])
  readFile "/etc/hosts" >>= check "synthetic origin" . (== "127.0.0.1 paper-api.alpaca.markets\n")
  readFile "/etc/nsswitch.conf" >>= check "files only" . (== "hosts: files\n")
  ca <- B.readFile "../bundle"
  trusted <- B.readFile "/etc/ssl/certs/ca-certificates.crt"
  check "fixture trust" (not (B.null ca) && trusted == ca)

check :: String -> Bool -> IO ()
check label ok = unless ok (fail label)

host :: B.ByteString
host = "paper-api.alpaca.markets"

type Peer = (TLS.Context -> IO ()) -> IO ()

serve :: S.Socket -> TLS.ServerParams -> Peer
serve listener params action = bracket (fst <$> S.accept listener) S.close $ \socket -> do
  ctx <- TLS.contextNew socket params
  TLS.handshake ctx
  TLS.getClientSNI ctx >>= check "paper SNI" . (== Just (B.unpack host))
  action ctx

common :: B.ByteString
common = " HTTP/1.1\r\nHost: paper-api.alpaca.markets\r\nConnection: close\r\nAccept-Encoding: identity\r\n" <>
  "APCA-API-KEY-ID: fixture-key\r\nAPCA-API-SECRET-KEY: fixture-secret\r\n"

expect :: TLS.Context -> B.ByteString -> IO ()
expect ctx wanted = unless (B.null wanted) $ do
  bytes <- TLS.recvData ctx
  check "unexpected paper request" (not (B.null bytes) && bytes `B.isPrefixOf` wanted)
  expect ctx (B.drop (B.length bytes) wanted)

respond :: B.ByteString -> B.ByteString -> B.ByteString
respond code payload = "HTTP/1.1 " <> code <> " Fixture\r\nContent-Length: " <>
  B.pack (show (B.length payload)) <> "\r\n\r\n" <> payload

withPeer :: (Peer -> IO ()) -> IO a -> IO a
withPeer script client = do
  checkIsolation
  credential <- TLS.credentialLoadX509 "../leaf" "../leaf.key" >>= either fail pure
  let defaults = TLS.defaultParamsServer
      params = defaults{TLS.serverShared=(TLS.serverShared defaults){TLS.sharedCredentials=TLS.Credentials [credential]}}
  bracket (S.socket S.AF_INET S.Stream S.defaultProtocol) S.close $ \listener -> do
    S.bind listener (S.SockAddrInet 443 (S.tupleToHostAddress (127,0,0,1)))
    S.listen listener 8
    (result,()) <- concurrently client (script (serve listener params))
    extra <- timeout 50000 (S.accept listener)
    case extra of
      Nothing -> pure result
      Just (sock,_) -> S.close sock >> fail "extra connection"
