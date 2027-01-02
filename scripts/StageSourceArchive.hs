module Main (main) where

import Control.Monad (unless)
import Data.List (isPrefixOf, unfoldr)
import System.Environment (getArgs)
import System.Exit (die)
import System.FilePath (normalise)
import System.IO (hSetEncoding, stdin, utf8)
import Verification.Archive.Source
  (Policy(Ollama), againstReference, againstSource, copyArchive, fileNames, stageArchive)

main :: IO ()
main = do
  args <- getArgs
  case args of
    ["copy", input, snapshot] -> copyArchive Ollama input snapshot
    ["release", snapshot, top, destination] -> do
      -- The caller checks the release digest before using this private snapshot.
      archive <- againstReference Ollama snapshot snapshot
      let files = fileNames archive
      unless (not (null files) && all ((top ++ "/") `isPrefixOf`) files)
        (die ("Expected release files beneath " ++ top))
      stageArchive destination archive >>= mapM_ putStrLn
    ["source", root, snapshot, top, destination] -> do
      hSetEncoding stdin utf8
      paths <- map normalise . unfoldr nextPath <$> getContents
      archive <- againstSource Ollama root top paths snapshot
      stageArchive destination archive >>= mapM_ putStrLn
    _ -> die "Expected copy INPUT SNAPSHOT, release SNAPSHOT TOP DEST, or source ROOT SNAPSHOT TOP DEST"

nextPath :: String -> Maybe (FilePath, String)
nextPath [] = Nothing
nextPath input =
  let (path, rest) = break (== '\0') input
  in Just (path, drop 1 rest)
