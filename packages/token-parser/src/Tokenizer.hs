{- | Split command text into whole tokens. Use 'fromArgs' for input that
has already been split, including the result of @getArgs@.
-}
module Tokenizer (
    -- * Whole arguments
    Token (..),
    fromArgs,
    tokenize,

    -- * Command text
    argument,

    -- * Word fragments
    fragment,
    singleQuoted,
    doubleQuoted,

    -- * Characters
    escaped,
    whitespace,

    -- * Re-export from Parser
    manyTill,
) where

import Control.Applicative (Alternative (many, (<|>)))
import Control.Monad (void)
import Data.Char (isSpace)
import Parser (
    ParseError,
    TextParser,
    Token (..),
    eof,
    fromArgs,
    literal,
    lookAhead,
    manyTill,
    parseAll,
    satisfy,
    someTill,
    token,
 )

{- | Split a complete line. Unescaped 'whitespace' separates words outside
quotes. Backslash quotes one character outside single quotes. Everything
between single quotes is literal. A dangling escape or an unclosed quote
fails with a nonempty diagnostic, including after a valid prefix.

The result contains only the arguments present in the input. No shell
expansion, option recognition, number conversion or command execution occurs.

>>> fmap (map lexeme) (tokenize "demo --text 'two words' --count 3")
Right ["demo","--text","two words","--count","3"]
>>> tokenize "  "
Right []
-}
tokenize :: String -> Either ParseError [Token]
tokenize = parseAll line

-- Only EOF ends a line. Let a malformed argument propagate its diagnostic.
line :: TextParser [Token]
line = spaces *> manyTill (Token <$> argument <* spaces) eof

spaces :: TextParser ()
spaces = void $ many whitespace

{- | Read the text of one argument. The line parser wraps it in 'Token'. Fail
on empty input or a leading separator. Leave the first unquoted, unescaped
'whitespace' character and the rest of the input untouched.

A word can join adjacent plain, single-quoted and double-quoted fragments.
Every success consumes input, even when the resulting string is empty.
Report a dangling escape or an unclosed quote with a nonempty diagnostic,
even after a valid fragment.

>>> runParser argument "pre\" two\"post tail"
Right ("pre twopost"," tail")
>>> runParser argument "'' rest"
Right (""," rest")
-}
argument :: TextParser String
argument = fmap concat $ someTill fragment argumentEnd

-- The surrounding line consumes the separator after the word.
argumentEnd :: TextParser ()
argumentEnd = eof <|> void (lookAhead whitespace)

{- | Read a single piece of a word. An empty quoted piece returns an empty
string while consuming both quotes. The first character selects the form.
-}
fragment :: TextParser String
fragment = fmap (: []) (plainChar <|> escaped) <|> singleQuoted <|> doubleQuoted

plainChar :: TextParser Char
plainChar = satisfy (\c -> not (isSpace c) && c `notElem` ['\\', '\'', '"'])

-- | Read a single-quoted fragment. Only the closing quote is special.
singleQuoted :: TextParser String
singleQuoted = literal '\'' *> manyTill singleQuotedChar (literal '\'')

singleQuotedChar :: TextParser Char
singleQuotedChar = satisfy (/= '\'')

-- | Read a double-quoted fragment, allowing 'escaped' characters.
doubleQuoted :: TextParser String
doubleQuoted = literal '\"' *> manyTill doubleQuotedChar (literal '\"')

doubleQuotedChar :: TextParser Char
doubleQuotedChar = escaped <|> satisfy (liftA2 (&&) (/= '\"') (/= '\\'))

{- | Read a backslash and exactly one following character, returning that
character unchanged. Fail if the input does not start with a backslash.
A backslash with no following character fails with a nonempty diagnostic.

Use this outside quotes and inside double quotes. Inside single quotes
the backslash itself is ordinary text. The surrounding 'argument' parser
decides which rule applies.

>>> runParser escaped "\\ next"
Right (' ',"next")
>>> runParser escaped "\\n!"
Right ('n',"!")
-}
escaped :: TextParser Char
escaped = literal '\\' *> token

{- | Read exactly one character accepted by 'isSpace', including Unicode spaces.

>>> runParser whitespace "\t  next"
Right ('\t',"  next")
-}
whitespace :: TextParser Char
whitespace = satisfy isSpace
