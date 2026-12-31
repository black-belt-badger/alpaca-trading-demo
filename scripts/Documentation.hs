{-# LANGUAGE OverloadedStrings #-}

module Main (main) where

import Control.Monad (forM_, unless, when)
import Data.Aeson (FromJSON(..), eitherDecodeFileStrict', withObject, (.:))
import Data.Char (isAlpha, isAlphaNum)
import Data.List (find, sort)
import qualified Data.Map.Strict as Map
import qualified Data.Set as Set
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Encoding as UTF8
import qualified Data.Text.IO as IO
import GHC.IO.Encoding (setLocaleEncoding)
import Network.HTTP.Types.URI (urlDecode, urlEncode)
import System.Directory (canonicalizePath, copyFile, doesDirectoryExist, doesFileExist, listDirectory)
import System.Environment (getArgs)
import System.Exit (ExitCode(..), die)
import System.FilePath (isAbsolute, takeDirectory, takeExtension, (</>))
import System.IO (utf8)
import System.IO.Temp (withSystemTempDirectory)
import System.Process (readProcessWithExitCode)
import Text.HTML.TagSoup (Tag(TagOpen), parseTags)

demo :: FilePath
demo = "alpaca-trading-demo"

main :: IO ()
main = do
  setLocaleEncoding utf8
  args <- getArgs
  case args of
    [checker, "--stage", cabalBundle, stackDocs] -> run checker True cabalBundle stackDocs
    [checker, cabalBundle, stackDocs] -> run checker False cabalBundle stackDocs
    _ -> die "Usage: Documentation.hs HADDOCK_BUNDLES [--stage] CABAL_BUNDLE STACK_DOCS"

run :: FilePath -> Bool -> FilePath -> FilePath -> IO ()
run checker prepare bundle stackDocs =
  forM_ [(bundle, False), (takeDirectory stackDocs, True)] $ \(root, stack) -> do
    let docs = root </> demo
    when prepare (stage stack docs)
    check checker root (takeDirectory (takeDirectory stackDocs)) stack

readDocument :: FilePath -> IO Text
readDocument path = T.replace "\r" "\n" . T.replace "\r\n" "\n" <$> IO.readFile path

stage :: Bool -> FilePath -> IO ()
stage stack docs = do
  when stack $ do
    files <- listDirectory docs
    forM_ [docs </> file | file <- files, takeExtension file == ".html" || file == "doc-index.json"] $
      rewrite (moveLinks "href=\\\"../" . moveLinks "href=\"../")
  rewrite repair (docs </> "Receipt.html")
  where
    rewrite f path = readDocument path >>= IO.writeFile path . f
    moveLinks prefix source = rejoin prefix tweak source
      where tweak part = prefix <> (if "../" `T.isPrefixOf` part then "" else "../") <> part

rejoin :: Text -> (Text -> Text) -> Text -> Text
rejoin prefix replace source = case T.splitOn prefix source of
  first : rest -> first <> T.concat (map replace rest)
  [] -> source

repair :: Text -> Text
repair source = foldr fix source dangling
  where
    attrs = attributes source
    dangling = Set.fromList [anchor | a <- attrs, lookup "class" a == Just "selflink"
                           , Just href <- [lookup "href" a], Just anchor <- [T.stripPrefix "#v:" href]
                           , not (any ((== Just ("v:" <> anchor)) . lookup "id") attrs)]
    fix name = rejoin open strip . T.replace (prefix <> " class=\"selflink\">#</a>") ""
      where
        prefix = "<a href=\"#v:" <> name <> "\""
        open = prefix <> ">"
        strip part = case T.breakOn "<" part of
          (label, end) | not (T.null label), Just rest <- T.stripPrefix "</a>" end -> label <> rest
          _ -> open <> part

attributes :: Text -> [[(Text, Text)]]
attributes source = [attrs | TagOpen _ attrs <- parseTags source]

htmlLinks :: Text -> [Text]
htmlLinks source = [url | attrs <- attributes source, (key,url) <- attrs, key `elem` ["href","src"], not (T.null url)]

inlineLinks :: Text -> Text -> [Text]
inlineLinks marker source
  | T.null suffix = []
  | otherwise = case T.breakOn ")" (T.drop (T.length marker) suffix) of
      (link, end) | not (T.null end) ->
        [link | not (T.null link)] ++ inlineLinks marker (T.drop 1 end)
      _ -> []
  where
    (_,suffix) = T.breakOn marker source

filesBelow :: FilePath -> IO [FilePath]
filesBelow directory = do
  names <- sort <$> listDirectory directory
  fmap concat $ traverse descend [directory </> name | name <- names]
  where
    descend path = do
      directoryEntry <- doesDirectoryExist path
      if directoryEntry then filesBelow path else pure [path]

data IndexEntry = IndexEntry Text Text Text

instance FromJSON IndexEntry where
  parseJSON = withObject "Haddock index entry" $ \row ->
    IndexEntry <$> row .: "module" <*> row .: "link" <*> row .: "display_html"

links :: FilePath -> IO [(FilePath, Text)]
links root = do
  let docs = root </> demo
      index = docs </> "doc-index.json"
      readLinks get path = map ((,) path) . get <$> readDocument path
  guides <- concat <$> traverse (readLinks (inlineLinks "](")) [root </> file | file <- ["README.md","GUIDE.md","FIXTURES.md","CHANGELOG.md"]]
  files <- filesBelow docs
  html <- concat <$> traverse (readLinks htmlLinks) [path | path <- files, takeExtension path == ".html"]
  css <- concat <$> traverse (readLinks (map (T.dropAround (`elem` (" \"'" :: String))) . inlineLinks "url("))
                             [path | path <- files, takeExtension path == ".css"]
  entries <- either die pure =<< (eitherDecodeFileStrict' index :: IO (Either String [IndexEntry]))
  let indexed (IndexEntry name url display) =
        (index,url) : [(docs </> T.unpack name ++ ".html",ref) | ref <- htmlLinks display]
  pure (guides ++ html ++ css ++ concatMap indexed entries)

require :: Bool -> String -> IO ()
require ok message = unless ok (die message)

check :: FilePath -> FilePath -> FilePath -> Bool -> IO ()
check checker root stackRoot stack = do
  let docs = root </> demo
  hoogle <- T.lines <$> readDocument (docs </> demo ++ ".txt")
  forM_ [("Main","main"), ("Walkthrough","transcript"), ("Check","paperCheck"), ("Receipt","render")] $
    \(modName, name) -> do
      attrs <- attributes <$> readDocument (docs </> modName ++ ".html")
      require (any ((== Just ("v:" <> name)) . lookup "id") attrs
               && any ((name <> " :: ") `T.isPrefixOf`) hoogle) ("missing documentation for " ++ T.unpack name)
  receipt <- htmlLinks <$> readDocument (docs </> "Receipt.html")
  forM_ [("api","Read","Failure"), ("client","Paper","PaperError")] $ \(short, name, anchor) -> do
    let pkg = "alpaca-trading-" <> short <> "-0.1.0.0"
        prefix = if stack then "../../" <> pkg <> "/" else "/package/" <> pkg <> "/docs/"
        required = prefix <> "Alpaca-Trading-" <> name <> ".html#t:" <> anchor
    require (required `elem` receipt) ("missing sibling reference " ++ T.unpack required)
  references <- concat <$> (links root >>= traverse (resolve root stackRoot stack))
  checkTargets checker references
  putStrLn ("PASS " ++ root ++ ": HTML, Hoogle and " ++ show (length references) ++ " local documentation links")

data Reference = Reference FilePath Text FilePath Text

resolve :: FilePath -> FilePath -> Bool -> (FilePath, Text) -> IO [Reference]
resolve root stackRoot stack (page,url)
  | scheme `elem` ["http","https"] = pure []
  | not (T.null scheme) || "//" `T.isPrefixOf` rawPath = unexpected
  | otherwise = do
      path <- decode rawPath
      fragment <- decode (T.drop 1 suffix)
      target <- case T.splitOn "/" path of
        ["","package","alpaca-trading-demo-0.1.0.0"] | not stack -> pure (root </> "README.md")
        "":"package":package:"docs":parts | not stack, not (null parts) ->
          pure (sibling (T.unpack package) </> T.unpack (T.intercalate "/" parts))
        _ | isAbsolute (T.unpack path) -> unexpected
          | T.null path -> pure page
          | otherwise -> pure (takeDirectory page </> T.unpack path)
      exists <- doesFileExist target
      require exists (problem target)
      canonical <- canonicalizePath target
      pure [Reference page url canonical fragment]
  where
    (withoutFragment,suffix) = T.breakOn "#" url
    rawPath = T.takeWhile (/= '?') withoutFragment
    scheme = case T.breakOn ":" rawPath of
      (name, rest) | not (T.null rest), Just (first,tailName) <- T.uncons name
                   , isAlpha first && T.all (\c -> isAlphaNum c || c `elem` ("+-." :: String)) tailName -> T.toLower name
      _ -> ""
    decode = either (die . show) pure . UTF8.decodeUtf8' . urlDecode False . UTF8.encodeUtf8
    unexpected = die (page ++ ": unexpected link " ++ T.unpack url)
    problem target = page ++ ": missing target " ++ T.unpack url ++ " at " ++ target
    sibling "alpaca-trading-api-0.1.0.0" = "../alpaca-trading-api/dist/doc/html/alpaca-trading-api"
    sibling "alpaca-trading-client-0.1.0.0" = "../alpaca-trading-client/dist/doc/html/alpaca-trading-client-0.1.0.0-docs"
    sibling package = stackRoot </> package

-- Resolve the trusted Cabal and Stack layouts above. Give the shared checker a
-- portable projection containing each referenced file and its original anchors.
checkTargets :: FilePath -> [Reference] -> IO ()
checkTargets checker refs = withSystemTempDirectory "demo-haddock-links" $ \work -> do
  let targets = Set.toAscList (Set.fromList [path | Reference _ _ path _ <- refs])
      names = Map.fromList [(path, show n ++ fileSuffix path) | (n,path) <- zip [(1 :: Int)..] targets]
      fileSuffix path = if takeExtension path `elem` [".html",".htm"] then ".html" else ".txt"
      href (Reference _ _ path anchor) =
        T.pack (names Map.! path) <> if T.null anchor then "" else "#" <> encoded anchor
      encoded = UTF8.decodeUtf8 . urlEncode True . UTF8.encodeUtf8
      escape = T.replace "<" "&lt;" . T.replace "\"" "&quot;" . T.replace "&" "&amp;"
  forM_ (Map.toList names) $ \(path,name) -> copyFile path (work </> name)
  IO.writeFile (work </> "links.md") $
    T.unlines ["<a href=\"" <> escape (href ref) <> "\">reference</a>" | ref <- refs]
  (status, _, err) <- readProcessWithExitCode checker ["check-markdown", work] ""
  unless (status == ExitSuccess) $
    case find (\ref -> (" " <> href ref <> "\n") `T.isInfixOf` T.pack err) refs of
      Just (Reference page url target _) -> die (page ++ ": missing target " ++ T.unpack url ++ " at " ++ target)
      Nothing -> die err
