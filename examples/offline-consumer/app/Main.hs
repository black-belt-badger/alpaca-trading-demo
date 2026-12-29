-- | Standalone caller linked against the installed packages.
module Main (main, snapshot) where

import Alpaca.Trading.Account (Account, account)
import Alpaca.Trading.Paper (PaperCredentials, PaperError, readPaper)
import Alpaca.Trading.Read (Outcome)
import qualified Data.ByteString as B
import Walkthrough (transcript)

-- | Real typed call for separately authorized use. Never invoked by main.
snapshot :: PaperCredentials -> IO (Either PaperError (Outcome Account))
snapshot credentials = readPaper credentials account

-- | Print the verified offline results.
main :: IO ()
main = maybe (fail "offline replay failed") B.putStr transcript
