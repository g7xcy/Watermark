-- | One argument after splitting, before any command-specific interpretation.
module Parser.Token (
    Token (..),
    fromArgs,
) where

{- | The text of a single argument. Quotes and escapes in a command line
have already been processed. Empty text, spaces, leading zeros and strings
that look like flags are all valid at this layer.
-}
newtype Token = Token {lexeme :: String}
    deriving (Eq, Show)

{- | Wrap an already separated argument list, such as the result of
@System.Environment.getArgs@. Never split, unquote or unescape an element.

>>> map lexeme (fromArgs ["a b", "", "003", "--fill"])
["a b","","003","--fill"]
-}
fromArgs :: [String] -> [Token]
fromArgs = map Token
