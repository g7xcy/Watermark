module ParserSpec (
    coreTests,
    satisfyTests,
    instanceTests,
    errorTests,
    choiceTests,
    combinatorTests,
    integerTests,
    completeTests,
    tests,
) where

import Control.Applicative (empty, many, (<|>))
import Control.Monad (forM_)
import Parser
import TestSupport (Test, expect)

-- A failed guard can be silent. An explicit diagnostic should have content.
reject :: (Show a) => Either ParseError a -> IO ()
reject (Left Empty) = pure ()
reject (Left (Message [])) = fail "expected a nonempty diagnostic"
reject (Left (Message _)) = pure ()
reject (Right result) = fail ("unexpected success: " ++ show result)

-- Exercise a token type unrelated to text without depending on an image codec.
data Bit = Zero | One
    deriving (Eq, Show)

type BitParser = Parser Bit

coreTests :: [Test]
coreTests =
    [
        ( "parser / runParser exposes the value and suffix"
        , let fixture = Parser $ \xs -> Right (One, xs)
           in expect (Right (One, "abc")) $ runParser fixture "abc"
        )
    ,
        ( "parser / token preserves spaces inside an argument"
        , expect (Right ("hello world", ["--fill"])) $ runParser token ["hello world", "--fill"]
        )
    ,
        ( "parser / token also works on bits and rejects empty input"
        , do
            expect (Right (Zero, [One])) $ runParser (token :: BitParser Bit) [Zero, One]
            reject $ runParser token ([] :: [Bit])
        )
    ,
        ( "parser / literal matches a whole token"
        , do
            expect (Right ((), ["x"])) $ runParser (literal "--fill") ["--fill", "x"]
            reject $ runParser (literal "--fill") ["--filled"]
            reject $ runParser (literal "--fill") []
        )
    ,
        ( "parser / eof checks the suffix"
        , do
            expect (Right ((), "")) $ runParser eof ""
            reject $ runParser eof "x"
        )
    ]

satisfyTests :: [Test]
satisfyTests =
    [
        ( "satisfy / return the matching token and leave its suffix"
        , expect (Right (One, [One, Zero])) $ runParser (satisfy (== One)) [One, One, Zero]
        )
    ,
        ( "satisfy / reject the first token silently without searching ahead"
        , expect (Left Empty) $ runParser (satisfy (== One)) [Zero, One]
        )
    ,
        ( "satisfy / preserve the token failure at end of input"
        , expect (runParser token "") $ runParser (satisfy (const True)) ""
        )
    ,
        ( "satisfy / allow the next branch to read the original input"
        , let choose = satisfy (== 'x') <|> token
           in expect (Right ('a', "x")) $ runParser choose "ax"
        )
    ]

-- Give a failure its own message so replacing it with a generic error is observable.
failure :: String -> TextParser a
failure message = Parser $ const (Left (Message message))

-- Compare the whole result, including the unconsumed suffix and any diagnostic.
checkIdentity :: (TextParser Char -> TextParser Char) -> IO ()
checkIdentity transform =
    forM_ [failure "some error", failure "empty", token] $ \parser ->
        forM_ ["1", "ab", ""] $ \input ->
            expect (runParser parser input) $ runParser (transform parser) input

instanceTests :: [Test]
instanceTests =
    [
        ( "parser / fmap changes the result and preserves failure"
        , do
            let size = length <$> (token :: ArgumentParser String)
            expect (Right (3, ["end"])) $ runParser size ["abc", "end"]
            reject $ runParser size []
        )
    ,
        ( "parser / pure preserves all input"
        , expect (Right (One, "ab")) $ runParser (pure One) "ab"
        )
    ,
        ( "parser / applicative parses from left to right"
        , do
            let pair = (,) <$> token <*> token
            expect (Right (('a', 'b'), "c")) $ runParser pair "abc"
            reject $ runParser pair "a"
            reject $ runParser pair ""
        )
    ,
        ( "parser / bind uses the previous value on the remaining input"
        , do
            let double = token >>= literal
            expect (Right ((), "b")) $ runParser double "aab"
            expect (Right ((), "a")) $ runParser double "bba"
            reject $ runParser double "ab"
            reject $ runParser double ""
        )
    ,
        ( "parser / fmap preserves a custom error across result types"
        , let word = failure "expected a word" :: TextParser String
           in expect (Left (Message "expected a word")) $ runParser (length <$> word) "ab"
        )
    ,
        ( "parser / applicative identity preserves results and argument errors"
        , checkIdentity (pure id <*>)
        )
    ,
        ( "parser / applicative keeps the function error when both parsers fail"
        , let
            functions = failure "expected a function" :: TextParser (Char -> Char)
            argument = failure "expected an argument"
           in
            expect (Left (Message "expected a function")) $ runParser (functions <*> argument) "ab"
        )
    ,
        ( "parser / monad right identity preserves results and initial errors"
        , checkIdentity (>>= pure)
        )
    ,
        ( "parser / bind preserves a continuation error after consuming a token"
        , let next c = failure ("unknown mode " ++ [c]) :: TextParser ()
           in expect (Left (Message "unknown mode x")) $ runParser (token >>= next) "xy"
        )
    ]

-- Include the former sentinel and a boundary value of the public String field.
sampleErrors :: [ParseError]
sampleErrors = [Empty, Message "", Message "empty", Message "expected a digit", Message "缺少参数"]

errorTests :: [Test]
errorTests =
    [
        ( "parse error / the old sentinel is a real diagnostic"
        , expect True (Empty /= Message "empty")
        )
    ,
        ( "parse error / mempty is Empty"
        , expect Empty mempty
        )
    ,
        ( "parse error / left identity"
        , forM_ sampleErrors $ \e -> expect e (Empty <> e)
        )
    ,
        ( "parse error / right identity"
        , forM_ sampleErrors $ \e -> expect e (e <> Empty)
        )
    ,
        ( "parse error / associativity"
        , forM_ sampleErrors $ \a ->
            forM_ sampleErrors $ \b ->
                forM_ sampleErrors $ \c ->
                    expect ((a <> b) <> c) (a <> (b <> c))
        )
    ,
        ( "parse error / combining diagnostics retains a diagnostic"
        , let messages = [err | err@(Message (_ : _)) <- sampleErrors]
           in forM_ messages $ \a ->
                forM_ messages $ \b ->
                    case a <> b of
                        Message (_ : _) -> pure ()
                        other -> fail ("lost diagnostics from " ++ show (a, b) ++ ", got " ++ show other)
        )
    ]

choiceTests :: [Test]
choiceTests =
    [
        ( "parser / empty fails silently on any input"
        , forM_ ["", "x"] $ expect (Left Empty) . runParser (empty :: TextParser ())
        )
    ,
        ( "parser / choice left identity preserves success and failure"
        , checkIdentity (empty <|>)
        )
    ,
        ( "parser / choice right identity preserves success and failure"
        , checkIdentity (<|> empty)
        )
    ,
        ( "parser / two failures use the error semigroup in branch order"
        , let
            left = failure "empty" :: TextParser ()
            right = failure "missing mode"
           in
            expect (Left (Message "empty" <> Message "missing mode")) $
                runParser (left <|> right) "1"
        )
    ,
        ( "parser / regrouping choices preserves diagnostics and remaining input"
        , let
            a = failure "expected a letter"
            c = failure "expected a digit"
           in
            forM_ [empty, token, failure "empty"] $ \b ->
                forM_ ["1x", ""] $ \input ->
                    expect (runParser ((a <|> b) <|> c) input) $
                        runParser (a <|> (b <|> c)) input
        )
    ,
        ( "parser / choice prefers the first success"
        , expect (Right ('a', "b")) $ runParser (token <|> pure 'z') "ab"
        )
    ,
        ( "parser / choice retries from the original input after a partial match"
        , do
            let branch = (literal 'a' *> literal 'b') <|> literal 'a'
            expect (Right ((), "c")) $ runParser branch "ac"
            expect (Right ((), "c")) $ runParser branch "abc"
            reject $ runParser branch "bc"
        )
    ,
        ( "parser / many stops before the first nonmatching token"
        , do
            let ones = many (One <$ literal One)
            expect (Right ([One, One], [Zero, One])) $ runParser ones [One, One, Zero, One]
            expect (Right ([], [Zero])) $ runParser ones [Zero]
        )
    ]

combinatorTests :: [Test]
combinatorTests =
    [
        ( "between / keep the body and require both delimiters"
        , do
            let bracketed = between (literal '[') (literal ']') token
            expect (Right ('x', "tail")) $ runParser bracketed "[x]tail"
            reject $ runParser bracketed "x]"
            reject $ runParser bracketed "[x"
        )
    ,
        ( "lookAhead / restore the whole input after a multi-token success"
        , let p = literal 'a' *> token
           in expect (Right ('b', "abc")) $ runParser (lookAhead p) "abc"
        )
    ,
        ( "lookAhead / retain the diagnostic from a failure after consuming a token"
        , let p = token *> (failure "missing value" :: TextParser Char)
           in expect (Left (Message "missing value")) $ runParser (lookAhead p) "a"
        )
    ,
        ( "manyTill / prefer the end even when the item also matches"
        , expect (Right ("", "rest")) $ runParser (manyTill token (literal '!')) "!rest"
        )
    ,
        ( "manyTill / backtrack after a partial match of a multi-token end"
        , let end = literal '*' *> literal '/'
           in expect (Right ("a*b", "c")) $ runParser (manyTill token end) "a*b*/c"
        )
    ,
        ( "manyTill / leave the separator when the end uses lookAhead"
        , let word = manyTill token (lookAhead (literal '\t'))
           in expect (Right ("ab", "\tcd")) $ runParser word "ab\tcd"
        )
    ,
        ( "manyTill / require the end even after a valid prefix"
        , reject $ runParser (manyTill token (literal '!')) "abc"
        )
    ,
        ( "someTill / require an item before testing the end"
        , do
            let word = someTill (satisfy (/= '!')) (literal '!')
            reject $ runParser word "!tail"
            expect (Right ("a", "tail")) $ runParser word "a!tail"
        )
    ,
        ( "someTill / keep the first item even if it could match the end"
        , expect (Right ("!", "tail")) $ runParser (someTill token (literal '!')) "!!tail"
        )
    ]

integerTests :: [Test]
integerTests =
    [
        ( "parser / integer consumes one signed decimal argument"
        , do
            expect (Right (-7, ["end"])) $ runParser integer ["-7", "end"]
            expect (Right (0, [])) $ runParser integer ["0"]
            expect (Right (12, [])) $ runParser integer ["0012"]
        )
    ,
        ( "parser / integer rejects missing, partial and nondecimal arguments"
        , do
            reject $ runParser integer []
            forM_ ["", "-", "+3", " 3", "3 ", "0x10", "3x", "3.0", "３"] $ \bad ->
                reject $ runParser integer [bad, "1"]
        )
    ,
        ( "parser / integer respects both Int bounds without wrapping"
        , do
            forM_ [minBound, maxBound] $ \bound ->
                expect (Right (bound, [])) $ runParser integer [show bound]
            let
                below = toInteger (minBound :: Int) - 1
                above = toInteger (maxBound :: Int) + 1
            forM_ [below, above] $ \bad -> reject $ runParser integer [show bad]
        )
    ]

completeTests :: [Test]
completeTests =
    [
        ( "parser / parseAll rejects leftover input even after success"
        , do
            expect (Right 'x') $ parseAll token "x"
            reject $ parseAll token "xy"
            expect (Right ()) $ parseAll eof ""
        )
    ,
        ( "parser / parseAll preserves silent and explicit failures"
        , do
            expect (Left Empty) $ parseAll (empty :: TextParser ()) "1"
            expect (Left (Message "empty")) $ parseAll (failure "empty" :: TextParser ()) "1"
        )
    ,
        ( "parser / parseAll propagates failures inside a sequence"
        , do
            let count = literal "--count" *> integer
            expect (Right 3) $ parseAll count ["--count", "3"]
            reject $ parseAll count ["--count"]
            reject $ parseAll count ["--count", "3", "4"]
            reject $ parseAll count ["--other", "3"]
        )
    ]

tests :: [Test]
tests =
    coreTests
        ++ satisfyTests
        ++ instanceTests
        ++ errorTests
        ++ choiceTests
        ++ combinatorTests
        ++ integerTests
        ++ completeTests
