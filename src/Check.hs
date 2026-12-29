-- | Sequential paper gate. The only sender is the installed Client.
module Check (paperCheck, bounded, Check, Progress, start, finish) where

import qualified Alpaca.Trading.Account as A
import qualified Alpaca.Trading.Assets as D
import qualified Alpaca.Trading.Clock as C
import qualified Alpaca.Trading.Orders as O
import qualified Alpaca.Trading.Positions as P
import Alpaca.Trading.Paper
import Alpaca.Trading.Read (TradingRead, Outcome(..), remaining, Presence(..))
import Control.Exception
import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except
import Data.Either (isRight)
import Data.IORef
import Data.Maybe (listToMaybe)
import Receipt
import qualified System.Posix.Env.ByteString as Env
import System.Timeout (timeout)

-- | Only safe outcomes survive interruption. True means a call was started.
data Progress = Progress Receipt Bool

-- | A stopped journey leaves its safe outcome in the progress record.
type Check = ExceptT () IO

-- | Reserve the next row before dispatch. No repeat or tenth call.
start :: IORef Progress -> Row -> IO ()
start ref row = do
  Progress done busy <- readIORef ref
  unless (not busy && take 1 (drop (length done) rows) == [row]) (fail "sequence")
  writeIORef ref (Progress done True)

-- | Commit the completed row in one update.
finish :: IORef Progress -> Row -> Result -> IO ()
finish ref row result = modifyIORef' ref $ \(Progress done _) ->
  Progress (done ++ [(row,result)]) False

-- | Bound the whole journey, including local preparation. Let asynchronous
-- cancellation escape. A synchronous exception never supplies diagnostic text.
bounded :: Int -> (IORef Progress -> Check ()) -> IO Receipt
bounded micros action = do
  ref <- newIORef (Progress [] False)
  outcome <- try (timeout micros (runExceptT (action ref)))
  reason <- case outcome of
    Left e | Just (SomeAsyncException _) <- fromException e -> throwIO e
           | otherwise -> pure Internal
    Right Nothing -> pure Deadline
    Right (Just _) -> pure Internal
  Progress done busy <- readIORef ref
  let stopped = case reverse done of
        (_, Failed _):_ -> True
        (_, Blocked _):_ -> True
        _ -> False
      next | stopped = Unattempted
           | busy = Failed reason
           | otherwise = Blocked reason
  -- Never accept a timeout or exception between the last update and return.
  let completed = case outcome of
        Right (Just (Right ())) -> True
        _ -> False
  pure $ case reverse done of
    (ClientOrder,Verified):rest | not completed -> reverse rest ++ [(ClientOrder,Failed reason)]
    (ClientOrder,Skipped):rest | not completed -> reverse rest ++ [(ClientOrder,Blocked reason)]
    _ -> done ++ zip (drop (length done) rows) (next : repeat Unattempted)

stop :: IORef Progress -> Row -> Result -> Check a
stop ref row result = liftIO (finish ref row result) >> throwE ()

-- | Nine calls at most. The caller budgets microseconds for the journey
-- within its process deadline, leaving time to report a stop.
paperCheck :: Int -> IO Receipt
paperCheck micros = bounded micros journey

journey :: IORef Progress -> Check ()
journey ref = do
  let prepare row = either (const (stop ref row (Blocked Validation))) pure
  directory <- prepare Account (D.assets D.noAssetFilters
    { D.filterStatus=Just "active", D.filterClass=Just "us_equity" })
  page <- prepare Account (O.orders O.noOrderFilters { O.status=Just "all", O.limit=Just 1 })
  key <- liftIO (Env.getEnv "ALPACA_PAPER_KEY_ID")
  secret <- liftIO (Env.getEnv "ALPACA_PAPER_SECRET_KEY")
  credentials <- case (key,secret) of
    (Just k, Just s) | Right pair <- paperCredentials k s -> pure pair
    _ -> stop ref Account (Blocked Credentials)

  let call :: Row -> TradingRead a -> (a -> Either Problem b) -> Check b
      call row request inspect = do
        liftIO (start ref row)
        response <- liftIO (readPaper credentials request)
        let reject = stop ref row . Failed
        case response of
          Left err -> reject (Client err)
          Right (Failure n err _) -> reject (Http n err)
          Right (Success rates value)
            | remaining rates == Just 0 -> reject Exhausted
            | otherwise -> case inspect value of
                Left err -> reject err
                Right result -> liftIO (finish ref row Verified) >> pure result
      skip row = liftIO (finish ref row Skipped)
      match condition = unless condition (Left Identity)

  call Account A.account (const (Right ()))
  call Clock C.clock (const (Right ()))
  first <- call Assets directory (maybe (Left NoAsset) Right . listToMaybe)
  detail <- prepare Asset (D.asset (D.assetId first))
  call Asset detail $ \a -> match (D.assetId a == D.assetId first &&
    common (present (D.cusip first)) (present (D.cusip a)))
  holding <- call Positions P.positions (Right . listToMaybe)
  ticket <- call Orders page $ \orders -> do
    let selected = listToMaybe orders
    unless (all validKeys selected) (Left Validation)
    pure selected

  case P.positionAssetId <$> holding of
    Nothing -> skip Position
    Just uid -> do
      request <- prepare Position (P.position uid)
      call Position request (match . (== uid) . P.positionAssetId)

  byNumber <- case ticket >>= O.orderId of
    Nothing -> skip Order >> pure Nothing
    Just uid -> do
      request <- prepare Order (O.order uid Nothing)
      call Order request $ \o -> do
        match (O.orderId o == Just uid && validKeys o && all (consistent o) ticket)
        pure (Just o)
  case ticket >>= O.clientOrderId of
    Nothing -> skip ClientOrder
    Just tag -> do
      request <- prepare ClientOrder (O.orderByClientId tag)
      call ClientOrder request $ \o -> match
        (O.clientOrderId o == Just tag && validKeys o &&
         all (consistent o) ticket && all (consistent o) byNumber)
  where
    present (Present v) = Just v
    present _ = Nothing

validKeys :: O.Order -> Bool
validKeys o = all (\uid -> isRight (O.order uid Nothing)) (O.orderId o)
           && all (isRight . O.orderByClientId) (O.clientOrderId o)

common :: Eq a => Maybe a -> Maybe a -> Bool
common (Just x) (Just y) = x == y
common _ _ = True

consistent :: O.Order -> O.Order -> Bool
consistent a b = and
  [ common (O.orderId a) (O.orderId b)
  , common (O.clientOrderId a) (O.clientOrderId b)
  , common (O.groupId a) (O.groupId b)
  , common (asset a) (asset b) ]
  where
    asset o = case O.orderAssetId o of
      Just (O.Reported uid) -> Just uid
      _ -> Nothing
