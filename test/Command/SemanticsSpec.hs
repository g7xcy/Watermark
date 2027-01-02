module Command.SemanticsSpec (semanticTests) where

import Command.Semantics (validateInvocation)
import Command.Syntax (Invocation (..), Option (..))
import Command.Types (Command (..), Mode (..), Target (..))
import Control.Monad (forM_, when)
import Data.List (isInfixOf, permutations)
import Watermark.Support (Test, expect)

import qualified Data.Text as T

-- Exercise validation directly, including values constructed outside the parser.
embed, verify :: [Option] -> Invocation
embed = EmbedForm "input.jpg" "marked.png"
verify = VerifyForm "marked.png"

sample :: T.Text
sample = T.pack "test_message"

reject :: Invocation -> IO ()
reject form = case validateInvocation form of
    Right _ -> fail "expected rejection"
    Left msg -> do
        when (null msg) $ fail "missing diagnostic"
        when (T.unpack sample `isInfixOf` msg) $ fail "diagnostic exposed watermark text"

semanticTests :: [Test]
semanticTests =
    [
        ( "semantics / help and extraction with either plan path"
        , do
            expect (Right Help) $ validateInvocation HelpForm
            let image = "dir/a b.png"
            forM_ [(Nothing, "dir/a b.png.plan"), (Just "saved.plan", "saved.plan")] $
                \(path, wanted) ->
                    expect (Right (Extract (Target image wanted))) $
                        validateInvocation (ExtractForm image path)
        )
    ,
        ( "semantics / default fill and plan preserve the exact text"
        , do
            let target = Target "marked.png" "marked.png.plan"
                value = T.pack " 小龙 🐉 "
            expect (Right (Embed "input.jpg" target value Fill)) $
                validateInvocation (embed [TextOption value])
            expect (Right (Verify target value)) $
                validateInvocation (verify [TextOption value])
        )
    ,
        ( "semantics / all embed option orders give the same command"
        , forM_ [Fill, Repeat 1, Repeat 3, Repeat maxBound] $ \mode -> do
            let options = [TextOption sample, PlanOption "p.plan", ModeOption mode]
                target = Target "marked.png" "p.plan"
            forM_ (permutations options) $ \opts ->
                expect (Right (Embed "input.jpg" target sample mode)) $
                    validateInvocation (embed opts)
        )
    ,
        ( "semantics / verify accepts either order but no encoding mode"
        , do
            let target = Target "marked.png" "p.plan"
            forM_ (permutations [TextOption sample, PlanOption "p.plan"]) $ \opts ->
                expect (Right (Verify target sample)) $ validateInvocation (verify opts)
            forM_ [Fill, Repeat 1] $ \mode ->
                reject (verify [TextOption sample, ModeOption mode])
        )
    ,
        ( "semantics / embed and verify need one nonempty text"
        , do
            forM_ [embed, verify] $ \form ->
                forM_ [[], [PlanOption "p.plan"], [TextOption T.empty]] $ reject . form
            reject (embed [ModeOption Fill])
        )
    ,
        ( "semantics / repeated text or plan fails even when values agree"
        , forM_ [embed, verify] $ \form -> do
            let text = TextOption sample
                plan = PlanOption "one.plan"
            forM_ [text, TextOption (T.pack "different")] $ \other ->
                reject (form [text, plan, other])
            forM_ [plan, PlanOption "two.plan"] $ \other ->
                reject (form [plan, text, other])
        )
    ,
        ( "semantics / reject duplicate and conflicting modes in either order"
        , forM_ [Fill, Repeat 2, Repeat 3] $ \first ->
            forM_ [Fill, Repeat 2, Repeat 3] $ \second ->
                reject (embed [ModeOption first, TextOption sample, ModeOption second])
        )
    ,
        ( "semantics / reject a nonpositive count before planning"
        , forM_ [minBound, -1, 0] $ \n ->
            reject (embed [TextOption sample, ModeOption (Repeat n)])
        )
    ,
        ( "semantics / reject empty image paths and non-PNG destinations"
        , do
            let opts = [TextOption sample]
            reject (EmbedForm "" "marked.png" opts)
            reject (EmbedForm "input.jpg" "" opts)
            reject (EmbedForm "input.jpg" "marked.jpg" opts)
            reject (ExtractForm "" Nothing)
            reject (VerifyForm "" opts)
        )
    ,
        ( "semantics / an explicitly empty plan path cannot select the default"
        , do
            reject (ExtractForm "marked.png" (Just ""))
            forM_ [embed, verify] $ \form ->
                reject (form [TextOption sample, PlanOption ""])
        )
    ]
