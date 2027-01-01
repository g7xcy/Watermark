{- | Command-line contracts for the watermark executable.

The application handles paths, arguments and user-facing errors. The
library owns the image representation, coding, embedding and voting.
-}
module Command (
    Mode (..),
    Target (..),
    Command (..),
    JobPlan,
    jobMode,
    imagePlan,
    bitLayout,
    Verification (..),
    parseCommand,
    planText,
    renderPlan,
    parsePlan,
    toPicture,
    embedFile,
    extractFile,
    verifyFile,
) where

import Data.Matrix (Shape)
import Data.Text (Text)
import IO.IO (Image8)
import Watermark.Embedding (Picture)
import Watermark.Fill (FillPlan)
import Watermark.Plan (Plan)

-- | Use all carriers, or write exactly the given number of whole copies.
data Mode = Fill | Repeat Int
    deriving (Eq, Show)

-- | The marked image and its companion plan.
data Target = Target
    { imagePath :: FilePath
    , planPath :: FilePath
    }
    deriving (Eq, Show)

-- | Only 'Embed' needs the original image. 'Verify' takes the expected text.
data Command
    = Help
    | Embed FilePath Target Text Mode
    | Extract Target
    | Verify Target Text
    deriving (Eq, Show)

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

{- | Parse arguments without the program name. Default to 'Fill' and
append @.plan@ to the marked image path unless @--plan@ is supplied.
Reject empty messages, duplicate flags and conflicting modes.
-}
parseCommand :: [String] -> Either String Command
parseCommand args = error "TODO: Command.parseCommand"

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
