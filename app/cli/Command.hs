{- | Command-line contracts for the watermark executable.

The application handles paths, arguments and user-facing errors. The
library owns the image representation, coding, embedding and voting.
-}
module Command (
    -- * Application commands
    Mode (..),
    Target (..),
    Command (..),
    parseCommand,
    parseCommandLine,
    parseTokens,
    renderParseError,

    -- * Inspecting the intermediate form
    Invocation (..),
    Option (..),
    commandParser,
    validateInvocation,

    -- * Image and payload plans
    JobPlan,
    jobMode,
    imagePlan,
    bitLayout,
    planText,
    renderPlan,
    parsePlan,

    -- * Image and file operations
    Verification (..),
    toPicture,
    embedFile,
    extractFile,
    verifyFile,
) where

import Command.Semantics (validateInvocation)
import Command.Syntax (Invocation (..), Option (..), commandParser)
import Command.Types (Command (..), Mode (..), Target (..))
import Control.Monad ((>=>))
import Data.Bifunctor (first)
import Data.Matrix (Shape)
import Data.Text (Text)
import IO.IO (Image8)
import Parser
import Tokenizer (tokenize)
import Watermark.Embedding (Picture)
import Watermark.Fill (FillPlan)
import Watermark.Plan (Plan)

{- | Parse the complete argument list, excluding the program name. Each
element is already one argument. Keep spaces, quotes and backslashes in it.
Wrap each element once, without applying the tokenizer again.

>>> parseCommand ["extract", "a b.png"]
Right (Extract (Target {imagePath = "a b.png", planPath = "a b.png.plan"}))
-}
parseCommand :: [String] -> Either String Command
parseCommand = parseTokens . fromArgs

{- | Read raw interactive text without the program name. Tokenize once
before passing the tokens to 'parseTokens'. Preserve tokenization
errors. Never echo the input line or the watermark in diagnostics.
-}
parseCommandLine :: String -> Either String Command
parseCommandLine = (first renderParseError . tokenize) >=> parseTokens

{- | Shared boundary for both input forms. Require complete input with
@parseAll commandParser@, render any parse error and pass a successful
'Invocation' to 'validateInvocation' exactly once. Keep interpretation
of individual tokens inside the grammar.
-}
parseTokens :: [Token] -> Either String Command
parseTokens _tokens = error "TODO: Command.parseTokens"

{- | Render a parser failure at the CLI boundary. Preserve nonempty
messages verbatim. Give silent failures and empty messages a nonempty
fallback without including the argument list.
-}
renderParseError :: ParseError -> String
renderParseError _err = error "TODO: Command.renderParseError"

{- | The image plan describes where to read. The bit layout describes
how to vote. Its size equals the actual bit count in either mode.
Only 'planText' and 'parsePlan' produce validated plans.
-}
data JobPlan = JobPlan Mode Plan FillPlan
    deriving (Eq, Show)

-- | Preserve the requested mode even when the lengths match exactly.
jobMode :: JobPlan -> Mode
jobMode (JobPlan mode _ _) = mode

-- | Includes both the available capacity and the actual bit count.
imagePlan :: JobPlan -> Plan
imagePlan (JobPlan _ plan _) = plan

-- | Covers only the bits that were actually written.
bitLayout :: JobPlan -> FillPlan
bitLayout (JobPlan _ _ layout) = layout

-- | Mismatches and total bits before and after majority voting.
data Verification = Verification
    { rawErrors :: Int
    , rawTotal :: Int
    , votedErrors :: Int
    , votedTotal :: Int
    }
    deriving (Eq, Show)

{- | Plan a nonempty UTF-8 message given its bit length. Use the v1
4 by 4 preset. Check that the requested count fits before multiplying.
-}
planText :: Mode -> Shape -> Int -> Either String JobPlan
planText _mode _shape _messageBits = error "TODO: Command.planText"

-- | Write the versioned, text-free metadata specified in doc/modules/Main.md.
renderPlan :: JobPlan -> String
renderPlan _plan = error "TODO: Command.renderPlan"

-- | Rebuild and validate both plans. Reject inconsistent or unknown input.
parsePlan :: String -> Either String JobPlan
parsePlan _contents = error "TODO: Command.parsePlan"

-- | Preserve RGBA8. Convert RGB8 and digital YCbCr8 to opaque RGBA8.
toPicture :: Image8 -> Picture
toPicture _image = error "TODO: Command.toPicture"

-- | Write a new PNG and its plan. Never replace the input or an existing file.
embedFile :: FilePath -> Target -> Text -> Mode -> IO (Either String ())
embedFile _input _target _text _mode = error "TODO: Command.embedFile"

-- | Recover the original UTF-8 text from just the marked image and plan.
extractFile :: Target -> IO (Either String Text)
extractFile _target = error "TODO: Command.extractFile"

{- | Compare with a known text of the same bit length. A completed
comparison returns 'Right' even for a mismatch. Ties are errors.
-}
verifyFile :: Target -> Text -> IO (Either String Verification)
verifyFile _target _expected = error "TODO: Command.verifyFile"
