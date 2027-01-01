module TokenSpec (tests) where

import Control.Applicative ((<|>))
import Control.Monad (forM_)
import Parser
import TestSupport (Test, expect)
import Tokenizer (tokenize)

tests :: [Test]
tests =
    [
        ( "fromArgs / wrap every argument exactly once, including empty strings"
        , do
            let args = ["a b", "", "小龙 🐉", "003", "'quoted'", "a\\b", "--fill"]
            expect args $ map lexeme (fromArgs args)
            expect [Token ""] $ fromArgs [""]
            expect [] $ fromArgs []
        )
    ,
        ( "tokenize / form one token for each complete word"
        , do
            let argv = ["pre twopost", "", "a b", "a\\b", "--fill"]
            expect (Right (fromArgs argv)) $
                tokenize "pre' two'post '' a\\ b 'a\\b' \"--fill\""
            expect (Right [Token "a b"]) $ tokenize "'a b'"
            expect [Token "'a b'"] $ fromArgs ["'a b'"]
        )
    ,
        ( "token / match a whole token and preserve the typed suffix"
        , do
            let flag = literal (Token "--text")
            expect (Right ((), [Token "003"])) $ runParser flag (fromArgs ["--text", "003"])
            expect (Left Empty) $ runParser flag [Token "--textual"]
        )
    ,
        ( "token / only the consuming parser assigns a meaning to 003"
        , do
            let text = literal (Token "--text") *> (lexeme <$> token)
                count = literal (Token "--repeat") *> tokenInteger
                pair = (,) <$> text <*> count
            expect (Right ("003", 3)) $
                tokenize "--text '003' --repeat 003" >>= parseAll pair
            expect (Right ("--fill", 2)) $
                parseAll pair (fromArgs ["--text", "--fill", "--repeat", "2"])
        )
    ,
        ( "tokenInteger / agree with integer at Int limits and on malformed input"
        , do
            let lo = toInteger (minBound :: Int)
                hi = toInteger (maxBound :: Int)
                values = ["", "+3", "-", "003", "-7", "3x", "３", "0", " 1"]
                limits = map show [lo - 1, lo, hi, hi + 1]
            forM_ ([] : map (: []) (values ++ limits)) $ \args ->
                expect (parseAll integer args) $ parseAll tokenInteger (fromArgs args)
            expect (Right (-7, [Token "tail"])) $ runParser tokenInteger (fromArgs ["-7", "tail"])
        )
    ,
        ( "tokenInteger / failed conversion leaves the complete token for another branch"
        , do
            let value = (Right <$> tokenInteger) <|> (Left . lexeme <$> token)
            expect (Right (Left "3x", [Token "tail"])) $ runParser value (fromArgs ["3x", "tail"])
            expect (Right (Right 3)) $ parseAll value [Token "003"]
        )
    ]
