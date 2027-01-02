{- | Grammar over 'Token' values, specified in doc/modules/Command.md.
Each terminal matches one whole token. Use @lexeme <$> token@ for text
and 'tokenInteger' where the grammar calls for a number.
Keep occurrences in source order so the semantic pass can detect conflicts.
All parsers in this module are pure. They never inspect the file system.
-}
module Command.Syntax (
    -- * Syntax tree
    Invocation (..),
    Option (..),

    -- * Command forms
    commandParser,
    helpParser,
    embedParser,
    extractParser,
    verifyParser,

    -- * Options allowed by each form
    embedOptionParser,
    verifyOptionParser,

    -- * Individual options
    textOptionParser,
    planOptionParser,
    modeOptionParser,
) where

import Command.Types
import Control.Applicative (Alternative (some), optional, (<|>))
import Data.List (isSuffixOf)
import Data.Text (Text, pack)
import Parser (
    Token (Token, lexeme),
    TokenParser,
    literal,
    positiveInt,
    satisfy,
 )

{- | A structural parse, before defaults and checks across options.
'EmbedForm' stores input then output. 'ExtractForm' records whether a
plan was given explicitly. The grammar requires at least one option
for embedding and verification, but does not enforce unique occurrences.
-}
data Invocation
    = HelpForm
    | EmbedForm FilePath FilePath [Option]
    | ExtractForm FilePath (Maybe FilePath)
    | VerifyForm FilePath [Option]
    deriving (Eq, Show)

-- | One occurrence. An explicit fill still occupies the mode slot.
data Option
    = TextOption Text
    | PlanOption FilePath
    | ModeOption Mode
    deriving (Eq, Show)

nonEmptyArgument :: TokenParser String
nonEmptyArgument = lexeme <$> satisfy (not . null . lexeme)

{- | Choose a command form by the first token. Use @parseAll commandParser@
at the boundary to reject any suffix. Keep repeated and conflicting options
for the semantic pass. Do not insert a default plan or mode here.
-}
commandParser :: TokenParser Invocation
commandParser = helpParser <|> embedParser <|> extractParser <|> verifyParser

-- | Match the single flag @--help@.
helpParser :: TokenParser Invocation
helpParser = HelpForm <$ literal (Token "--help")

{- | Match @embed@, a nonempty input path, a PNG destination and one or
more embedding options. Keep every option in order.
-}
embedParser :: TokenParser Invocation
embedParser =
    literal (Token "embed")
        *> (EmbedForm <$> nonEmptyArgument)
        <*> pngPath
        <*> some embedOptionParser

-- | Match @extract@ and a nonempty path, optionally followed by one plan.
extractParser :: TokenParser Invocation
extractParser =
    literal (Token "extract")
        *> (ExtractForm <$> nonEmptyArgument)
        <*> optional planArgument

-- | Match @verify@, a nonempty path and one or more verification options.
verifyParser :: TokenParser Invocation
verifyParser =
    literal (Token "verify")
        *> (VerifyForm <$> nonEmptyArgument)
        <*> some verifyOptionParser

-- | Parse one text, plan or mode option, leaving the suffix untouched.
embedOptionParser :: TokenParser Option
embedOptionParser = textOptionParser <|> planOptionParser <|> modeOptionParser

-- | Parse one text or plan option. Verification has no mode flag.
verifyOptionParser :: TokenParser Option
verifyOptionParser = textOptionParser <|> planOptionParser

{- | Consume @--text@ and one nonempty argument verbatim, even if it
looks like a flag. Preserve leading zeros and all whitespace.
-}
textOptionParser :: TokenParser Option
textOptionParser = literal (Token "--text") *> (TextOption . pack <$> nonEmptyArgument)

planArgument :: TokenParser FilePath
planArgument = literal (Token "--plan") *> nonEmptyArgument

-- | Consume @--plan@ and one nonempty path.
planOptionParser :: TokenParser Option
planOptionParser = PlanOption <$> planArgument

{- | Consume @--fill@ alone or @--repeat@ with one positive decimal
'Int'. Accept leading zeros. Reject signs, overflow and trailing junk.
-}
modeOptionParser :: TokenParser Option
modeOptionParser =
    ModeOption Fill <$ literal (Token "--fill")
        <|> literal (Token "--repeat") *> (ModeOption . Repeat <$> positiveInt)

pngPath :: TokenParser FilePath
pngPath = lexeme <$> satisfy (isSuffixOf ".png" . lexeme)
