module TokenizerSpec (escapedTests, argumentTests, lineTests, tests) where

import Control.Monad (forM_, (>=>))
import Parser (ParseError (..), integer, literal, parseAll, runParser)
import TestSupport (Test, expect)
import Tokenizer (argument, escaped, tokenize)

reject :: (Show a) => Either ParseError a -> IO ()
reject (Left _) = pure ()
reject (Right x) = fail ("unexpected success " ++ show x)

diagnostic :: (Show a) => Either ParseError a -> IO ()
diagnostic (Left (Message (_ : _))) = pure ()
diagnostic result = fail ("expected a nonempty error message, got " ++ show result)

escapedTests :: [Test]
escapedTests =
    [
        ( "escaped / require a backslash at the current position"
        , forM_ ["", "x", "a\\b", " \\x"] $ reject . runParser escaped
        )
    ,
        ( "escaped / a lone backslash needs a diagnostic"
        , diagnostic $ runParser escaped "\\"
        )
    ,
        ( "escaped / consume two characters and leave even the next escape untouched"
        , expect (Right ('a', "\\b tail")) $ runParser escaped "\\a\\b tail"
        )
    ,
        ( "escaped / return whitespace literally, including an actual newline"
        , forM_ [' ', '\t', '\n', '\x3000'] $ \c ->
            expect (Right (c, " end")) $ runParser escaped ('\\' : c : " end")
        )
    ,
        ( "escaped / allow either quote and the backslash itself"
        , forM_ ['\'', '"', '\\'] $ \c ->
            expect (Right c) $ parseAll escaped ['\\', c]
        )
    ,
        ( "escaped / preserve letters and Unicode without decoding escape sequences"
        , forM_ ['n', 't', '0', '龙', '🐉'] $ \c ->
            expect (Right c) $ parseAll escaped ['\\', c]
        )
    ]

argumentTests :: [Test]
argumentTests =
    [
        ( "argument / leave the separator for the caller"
        , expect (Right ("alpha", "  beta")) $ runParser argument "alpha  beta"
        )
    ,
        ( "argument / require a word at the current position"
        , do
            reject $ runParser argument ""
            reject $ runParser argument "\tx"
        )
    ,
        ( "argument / quoted empty text consumes its delimiters"
        , do
            expect (Right ("", " end")) $ runParser argument "'' end"
            expect (Right ("", "")) $ runParser argument "\"\""
        )
    ,
        ( "argument / adjacent fragments form one word"
        , expect (Right ("pre twopost", "\tx")) $ runParser argument "pre\" two\"'post'\tx"
        )
    ,
        ( "argument / a single-quoted backslash is literal"
        , expect (Right ("a\\b\" c", "")) $ runParser argument "'a\\b\" c'"
        )
    ,
        ( "argument / backslash quotes one character outside single quotes"
        , do
            expect (Right ("a b", " c")) $ runParser argument "a\\ b c"
            expect (Right ("a\"b\\c", "")) $ runParser argument "\"a\\\"b\\\\c\""
        )
    ,
        ( "argument / only single quotes keep a backslash before the letter n"
        , do
            expect (Right ("n", " end")) $ runParser argument "\\n end"
            expect (Right ("n", " end")) $ runParser argument "\"\\n\" end"
            expect (Right ("\\n", " end")) $ runParser argument "'\\n' end"
        )
    ,
        ( "argument / reject a broken fragment even after a valid prefix"
        , do
            diagnostic $ runParser argument "pre'open"
            diagnostic $ runParser argument "a\"b"
            diagnostic $ runParser argument "word\\"
        )
    ]

lineTests :: [Test]
lineTests =
    [
        ( "tokenize / blank input has no arguments"
        , do
            expect (Right []) $ tokenize ""
            expect (Right []) $ tokenize "  \t\r\n"
        )
    ,
        ( "tokenize / separate on whitespace only outside quotes"
        , expect (Right ["one", "two", "three"]) $ tokenize " \tone  two\x3000three\n"
        )
    ,
        ( "tokenize / preserve empty words, spaces and Unicode"
        , expect (Right ["", " 小龙 🐉 ", "", "end"]) $ tokenize "'' \" 小龙 🐉 \" \"\" end"
        )
    ,
        ( "tokenize / preserve a quoted path and an escaped space"
        , expect (Right ["dir/a b.jpg", "a b.png"]) $ tokenize "'dir/a b.jpg' a\\ b.png"
        )
    ,
        ( "tokenize / do not interpret flags, numbers or shell syntax"
        , expect (Right ["--count", "003", "-1", "$HOME", "*", "#", "|", ";"]) $
            tokenize "--count 003 -1 $HOME * # | ;"
        )
    ,
        ( "tokenize / never return a partial list on malformed input"
        , do
            diagnostic $ tokenize "ok 'open"
            diagnostic $ tokenize "ok \"open"
            diagnostic $ tokenize "ok tail\\"
            diagnostic $ tokenize "ok \"tail\\"
        )
    ,
        ( "tokenize / compose with complete argument parsing"
        , do
            let count = tokenize >=> parseAll (literal "--count" *> integer)
            expect (Right 3) $ count "--count '003'"
            reject $ count "--count 3 extra"
            reject $ count "--count 3x"
        )
    ]

tests :: [Test]
tests = escapedTests ++ argumentTests ++ lineTests
