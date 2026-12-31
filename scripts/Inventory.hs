module Main (main) where

import qualified Data.ByteString as Bytes
import Data.Char (isSpace)
import Data.List (stripPrefix, tails)
import qualified Data.Set as Set
import Control.Monad (forM_, unless)
import System.Directory (canonicalizePath, doesFileExist, doesPathExist, listDirectory)
import System.Exit (die, exitFailure)
import System.FilePath.Posix (isAbsolute, makeRelative, splitDirectories, (</>))
import System.IO
  ( IOMode(ReadMode), hGetContents', hSetEncoding, hSetNewlineMode
  , stderr, universalNewlineMode, utf8, withFile
  )
import System.Posix.Files (getSymbolicLinkStatus, isDirectory, isRegularFile)
import Verification.Archive.Inventory
  ( Expected(..), Member(..), compareInventory, parseSHA256, renderReport
  , sha256, validPath
  )

main :: IO ()
main = do
  checkGuideLinks
  ledger <- readDocument "FIXTURES.md"
  let expected = [entry | Just entry <- map ledgerEntry (lines ledger)]
  let unique = Set.fromList [path | Expected path _ _ <- expected]
  unless (not (null expected) && Set.size unique == length expected) $
    die "empty or duplicate FIXTURES.md entries"
  checkout <- doesPathExist ".git"
  paths <- listDirectory "."
  members <- concat <$> traverse (observe checkout) (filter (`notElem` ignored) paths)
  case compareInventory expected members of
    [] -> putStrLn "PASS guide links and source ledger"
    problems -> Bytes.hPut stderr (renderReport problems) >> exitFailure
  where
    ignored = [".git", ".stack-work", "dist-newstyle", "dist", ".gitignore", "FIXTURES.md"]

readDocument :: FilePath -> IO String
readDocument path = withFile path ReadMode $ \handle -> do
  hSetEncoding handle utf8
  hSetNewlineMode handle universalNewlineMode
  hGetContents' handle

checkGuideLinks :: IO ()
checkGuideLinks = do
  root <- canonicalizePath "."
  forM_ ["README.md", "GUIDE.md", "CHANGELOG.md", "FIXTURES.md", "LICENSE", "offline.txt"] $ \page -> do
    exists <- doesFileExist page
    unless exists (die ("missing " ++ page))
    source <- readDocument page
    let links = [target | ']':'(':rest <- tails source,
                          (target, ')':_) <- [break (== ')') rest], not (null target)]
    forM_ links $ \target -> do
      resolved <- canonicalizePath (root </> target)
      let relative = makeRelative root resolved
      present <- doesFileExist resolved
      unless (present && not (isAbsolute relative) && ".." `notElem` splitDirectories relative) $
        die ("broken link " ++ target)

ledgerEntry :: String -> Maybe Expected
ledgerEntry line = do
  let (hex, rest) = splitAt 64 line
  digest <- parseSHA256 hex
  path <- stripPrefix "  " rest
  -- The Markdown ledger uses lowercase GNU sha256sum rows.
  if null path || any isSpace path || show digest /= hex
    then Nothing
    else Just (Expected path digest Nothing)

observe :: Bool -> FilePath -> IO [Member]
observe checkout path
  | checkout && path == ".github/workflows/ci.yml" = pure []
  | not (validPath path) = pure [Unsupported path]
  | otherwise = do
      status <- getSymbolicLinkStatus path
      if isDirectory status
        then do
          children <- listDirectory path
          concat <$> traverse (observe checkout . (path </>)) children
        else if isRegularFile status
          then do
            bytes <- Bytes.readFile path
            pure [Regular path (sha256 bytes) False]
          else pure [Unsupported path]
