{- | Command values shared by the grammar and the application.
The command-line entry points supply defaults before returning a 'Command'.
These constructors remain available for tests and other callers.
-}
module Command.Types (
    Mode (..),
    Target (..),
    Command (..),
) where

import Data.Text (Text)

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
