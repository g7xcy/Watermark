module Main (main) where

import Control.Exception (SomeException, displayException, try)
import Control.Monad (forM, unless)
import Data.List (intercalate)
import System.Environment (getArgs)
import System.Exit (die, exitFailure)
import TestSupport (Test)

import qualified ParserSpec as Parser
import qualified TokenSpec
import qualified TokenizerSpec as Tokenizer

allTests :: [Test]
allTests = Parser.tests ++ TokenSpec.tests ++ Tokenizer.tests

groups :: [(String, [Test])]
groups =
    [ ("--parser-core", Parser.coreTests)
    , ("--parser-satisfy", Parser.satisfyTests)
    , ("--parser-instances", Parser.instanceTests)
    , ("--parser-errors", Parser.errorTests)
    , ("--parser-choice", Parser.choiceTests)
    , ("--parser-combinators", Parser.combinatorTests)
    , ("--parser-integer", Parser.integerTests)
    , ("--parser-complete", Parser.completeTests)
    , ("--parser", Parser.tests)
    , ("--tokens", TokenSpec.tests)
    , ("--tokenizer-whitespace", Tokenizer.whitespaceTests)
    , ("--parser-whitespace", Tokenizer.whitespaceTests) -- Original test selector.
    , ("--tokenizer-escaped", Tokenizer.escapedTests)
    , ("--tokenizer-argument", Tokenizer.argumentTests)
    , ("--tokenizer-line", Tokenizer.lineTests)
    , ("--tokenizer", Tokenizer.tests)
    , ("--all", allTests)
    ]

main :: IO ()
main = do
    args <- getArgs
    tests <- case args of
        [] -> pure allTests
        [flag] | Just selected <- lookup flag groups -> pure selected
        _ -> die $ "Choose one of " ++ intercalate ", " (map fst groups)
    results <- forM tests $ \(name, action) -> do
        result <- try action :: IO (Either SomeException ())
        case result of
            Right () -> putStrLn ("PASS  " ++ name) >> pure True
            Left err -> do
                putStrLn ("FAIL  " ++ name ++ "\n      " ++ displayException err)
                pure False
    putStrLn (show (length (filter id results)) ++ "/" ++ show (length tests) ++ " passed")
    unless (and results) exitFailure
