module Command.SyntaxSpec (
    optionTests,
    syntaxTests,
) where

import Command.Syntax (
    Invocation (..),
    Option (..),
    commandParser,
    embedOptionParser,
    embedParser,
    extractParser,
    helpParser,
    modeOptionParser,
    planOptionParser,
    textOptionParser,
    verifyOptionParser,
    verifyParser,
 )
import Command.Types (Mode (..))
import Control.Monad (forM_)
import Parser (ParseError, Token (..), TokenParser, fromArgs, parseAll, runParser)
import Tokenizer (tokenize)
import Watermark.Support (Test, expect)

import qualified Data.Text as T

-- Keep fixtures in argv form, with exactly one token per argument.
parseArgs :: TokenParser a -> [String] -> Either ParseError a
parseArgs parser = parseAll parser . fromArgs

reject :: TokenParser a -> [String] -> IO ()
reject parser args = case parseArgs parser args of
    Left _ -> pure ()
    Right _ -> fail ("unexpected syntax success for " ++ show args)

optionTests :: [Test]
optionTests =
    [
        ( "text option / keep one argument verbatim, even when it looks like a flag"
        , forM_ ["003", " 小龙 🐉 ", "  ", "--fill"] $ \value ->
            expect (Right (TextOption (T.pack value), [Token "--fill"])) $
                runParser textOptionParser (fromArgs ["--text", value, "--fill"])
        )
    ,
        ( "plan option / keep the path together and leave the next option untouched"
        , expect (Right (PlanOption "two words.plan", [Token "--text", Token "x"])) $
            runParser planOptionParser (fromArgs ["--plan", "two words.plan", "--text", "x"])
        )
    ,
        ( "mode option / fill takes no value and repeat consumes one positive Int"
        , do
            expect (Right (ModeOption Fill, [Token "3"])) $
                runParser modeOptionParser (fromArgs ["--fill", "3"])
            expect (Right (ModeOption (Repeat 3), [Token "--text"])) $
                runParser modeOptionParser (fromArgs ["--repeat", "003", "--text"])
            expect (Right (ModeOption (Repeat maxBound))) $
                parseArgs modeOptionParser ["--repeat", show (maxBound :: Int)]
        )
    ,
        ( "mode option / reject signs, zero, nondecimal input and overflow"
        , do
            let overflow = show (toInteger (maxBound :: Int) + 1)
            forM_ ["0", "000", "-1", "+2", "1.5", "3x", "３", " 3", overflow] $ \value ->
                reject modeOptionParser ["--repeat", value]
        )
    ,
        ( "options / require a nonempty value and the correct flag"
        , do
            forM_
                [ (textOptionParser, "--text")
                , (planOptionParser, "--plan")
                , (modeOptionParser, "--repeat")
                ] $
                \(parser, flag) -> do
                    reject parser [flag]
                    reject parser [flag, ""]
            reject textOptionParser ["--plan", "x"]
            reject planOptionParser ["--text", "x"]
            reject modeOptionParser ["--text", "3"]
        )
    ,
        ( "options / only embed accepts mode options"
        , do
            forM_ [embedOptionParser, verifyOptionParser] $ \parser -> do
                expect (Right (TextOption (T.pack "x"))) $ parseArgs parser ["--text", "x"]
                expect (Right (PlanOption "p")) $ parseArgs parser ["--plan", "p"]
                reject parser ["--other"]
            expect (Right (ModeOption Fill)) $ parseArgs embedOptionParser ["--fill"]
            reject verifyOptionParser ["--fill"]
            reject verifyOptionParser ["--repeat", "3"]
        )
    ]

syntaxTests :: [Test]
syntaxTests =
    [
        ( "syntax / require a known command and complete input"
        , do
            expect (Right HelpForm) $ parseArgs helpParser ["--help"]
            expect (Right HelpForm) $ parseArgs commandParser ["--help"]
            forM_ [[], ["help"], ["--help", "extra"], ["unknown"]] $ reject commandParser
        )
    ,
        ( "syntax / embed retains option order without inserting defaults"
        , do
            let args = ["embed", "in.jpg", "a b.png", "--plan", "p", "--text", "003"]
                form = EmbedForm "in.jpg" "a b.png" [PlanOption "p", TextOption (T.pack "003")]
            expect (Right form) $ parseArgs embedParser args
            expect (Right form) $ parseArgs commandParser args
        )
    ,
        ( "syntax / interpret equal lexemes only at their grammar positions"
        , do
            let opts = [TextOption (T.pack "003"), ModeOption (Repeat 3)]
                wanted = Right (EmbedForm "i" "o.png" opts)
                line = "embed i o.png --text '003' --repeat 003"
            expect wanted $ tokenize line >>= parseAll commandParser
            expect wanted $
                parseArgs commandParser ["embed", "i", "o.png", "--text", "003", "--repeat", "003"]
        )
    ,
        ( "syntax / leave duplicates, mode conflicts and missing text for validation"
        , do
            let opts = [ModeOption Fill, ModeOption (Repeat 2), ModeOption Fill]
            expect (Right (EmbedForm "i" "o.png" opts)) $
                parseArgs commandParser ["embed", "i", "o.png", "--fill", "--repeat", "2", "--fill"]
        )
    ,
        ( "syntax / verify retains every occurrence of its options"
        , do
            let args = ["verify", "x.png", "--text", "a", "--plan", "p", "--text", "b"]
                opts = [TextOption (T.pack "a"), PlanOption "p", TextOption (T.pack "b")]
            expect (Right (VerifyForm "x.png" opts)) $ parseArgs verifyParser args
            expect (Right (VerifyForm "x.png" [PlanOption "p"])) $
                parseArgs commandParser ["verify", "x.png", "--plan", "p"]
        )
    ,
        ( "syntax / extract accepts zero or one explicit plan"
        , do
            let args = ["extract", "x.png"]
            expect (Right (ExtractForm "x.png" Nothing)) $ parseArgs extractParser args
            expect (Right (ExtractForm "x.png" (Just "p"))) $
                parseArgs commandParser (args ++ ["--plan", "p"])
            forM_ [["--plan", "p", "--plan", "q"], ["--text", "x"], ["--fill"]] $ \suffix ->
                reject commandParser (args ++ suffix)
        )
    ,
        ( "syntax / require paths, a PNG destination and nonempty option lists"
        , forM_
            [ ["extract", ""]
            , ["verify", "", "--text", "x"]
            , ["embed", "", "a.png", "--text", "x"]
            , ["embed", "i", "", "--text", "x"]
            , ["embed", "i", "o.png.jpg", "--text", "x"]
            , ["embed", "i", "o.png"]
            , ["verify", "x.png"]
            ]
            (reject commandParser)
        )
    ,
        ( "syntax / reject malformed suffixes after a valid option"
        , do
            let args = ["verify", "x.png", "--text", "ok"]
            forM_ [["--plan"], ["--text", ""], ["--repeat", "1"], ["--other"], ["extra"]] $
                \suffix -> reject commandParser (args ++ suffix)
        )
    ]
