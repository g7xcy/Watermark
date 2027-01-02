module TokenizerSpec (
    whitespaceTests,
    escapedTests,
    argumentTests,
    lineTests,
    tests,
) where

import Control.Monad (forM_, (>=>))
import Parser (ParseError (..), literal, parseAll, runParser, token, tokenInteger)
import TestSupport (Test, expect)
import Tokenizer (Token (..), argument, escaped, tokenize, whitespace)

reject :: (Show a) => Either ParseError a -> IO ()
reject (Left _) = pure ()
reject (Right x) = fail ("unexpected success " ++ show x)

diagnostic :: (Show a) => Either ParseError a -> IO ()
diagnostic (Left (Message (_ : _))) = pure ()
diagnostic result = fail ("expected a nonempty error message, got " ++ show result)

whitespaceTests :: [Test]
whitespaceTests =
    [
        ( "whitespace / consume just one ASCII separator, including line breaks"
        , forM_ " \t\n\r\v\f" $ \c ->
            expect (Right (c, " next")) $ runParser whitespace (c : " next")
        )
    ,
        ( "whitespace / preserve nonbreaking and ideographic spaces"
        , forM_ ['\x00a0', '\x3000'] $ \c ->
            expect (Right (c, "word")) $ runParser whitespace (c : "word")
        )
    ,
        ( "whitespace / reject other characters and empty input"
        , do
            forM_ ["a ", "\\ ", "\x200b"] $ expect (Left Empty) . runParser whitespace
            expect (runParser token "") $ runParser whitespace ""
        )
    ]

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
    ,
        ( "argument / keep the diagnostic for a dangling escape inside double quotes"
        , do
            diagnostic $ runParser argument "\"tail\\"
            diagnostic $ runParser argument "pre\"tail\\"
            expect (Right ("tail\\", " end")) $ runParser argument "\"tail\\\\\" end"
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
        , expect (Right (map Token ["one", "two", "three"])) $
            tokenize " \tone  two\x3000three\n"
        )
    ,
        ( "tokenize / preserve empty words, spaces and Unicode"
        , expect (Right (map Token ["", " 小龙 🐉 ", "", "end"])) $
            tokenize "'' \" 小龙 🐉 \" \"\" end"
        )
    ,
        ( "tokenize / preserve a quoted path and an escaped space"
        , expect (Right (map Token ["dir/a b.jpg", "a b.png"])) $
            tokenize "'dir/a b.jpg' a\\ b.png"
        )
    ,
        ( "tokenize / do not interpret flags, numbers or shell syntax"
        , expect (Right (map Token ["--count", "003", "-1", "$HOME", "*", "#", "|", ";"])) $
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
            let count = tokenize >=> parseAll (literal (Token "--count") *> tokenInteger)
            expect (Right 3) $ count "--count '003'"
            reject $ count "--count 3 extra"
            reject $ count "--count 3x"
        )
    ,
        ( "tokenize / separate words only at unquoted, unescaped whitespace"
        , expect (Right (map Token ["abc", "", "a b", ""])) $
            tokenize "\ta'b'\"c\"\x3000''  a\\ b  \"\"\r\n"
        )
    ,
        ( "tokenize / preserve an argument's diagnostic with or without earlier words"
        , forM_ ["'open", "pre\"open", "tail\\", "\"tail\\"] $ \bad ->
            case runParser argument bad of
                Left err@(Message (_ : _)) -> do
                    expect (Left err) $ tokenize bad
                    expect (Left err) $ tokenize ("ok ''  " ++ bad)
                result -> fail ("expected an argument diagnostic, got " ++ show result)
        )
    ]

tests :: [Test]
tests = whitespaceTests ++ escapedTests ++ argumentTests ++ lineTests
