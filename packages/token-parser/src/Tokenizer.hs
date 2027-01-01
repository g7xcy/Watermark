{- | Split raw command text into arguments. A caller that already has
individual arguments can pass them directly to 'Parser.parseAll'.
-}
module Tokenizer (
    escaped,
    whitespace,
    singleQuoted,
    doubleQuoted,
    manyTill,
    fragment,
    argument,
    tokenize,
) where

import Control.Applicative (Alternative (many, (<|>)))
import Control.Monad (void)
import Data.Char (isSpace)
import Parser (
    ParseError,
    TextParser,
    eof,
    literal,
    lookAhead,
    manyTill,
    parseAll,
    satisfy,
    someTill,
    token,
 )

plainChar :: TextParser Char
plainChar = satisfy (\c -> (not . isSpace) c && c /= '\\' && c /= '\'' && c /= '\"')

{- | Read a backslash and exactly one following character, returning that
character unchanged. Fail if the input does not start with a backslash.
A lone backslash must fail with a nonempty 'Message'.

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

whitespace :: TextParser Char
whitespace = satisfy isSpace

singleQuotedChar :: TextParser Char
singleQuotedChar = satisfy (/= '\'')

doubleQuotedChar :: TextParser Char
doubleQuotedChar = escaped <|> satisfy (liftA2 (&&) (/= '\"') (/= '\\'))

singleQuoted :: TextParser String
singleQuoted = literal '\'' *> manyTill singleQuotedChar (literal '\'')

doubleQuoted :: TextParser String
doubleQuoted = literal '\"' *> manyTill doubleQuotedChar (literal '\"')

{- | Read one argument starting at the first character of a word. Fail
on empty input or a leading separator. Leave the first unquoted, unescaped
'whitespace' character and the rest of the input untouched.

A word can join adjacent plain, single-quoted and double-quoted fragments.
Every success consumes input, even when the resulting string is empty.
Report a dangling escape or an unclosed quote with a nonempty 'Message',
even after a valid fragment.

>>> runParser argument "pre\" two\"post tail"
Right ("pre twopost"," tail")
>>> runParser argument "'' rest"
Right (""," rest")
-}
fragment :: TextParser String
fragment = singleQuoted <|> doubleQuoted <|> fmap (: []) plainChar <|> fmap (: []) escaped

argumentEnd :: TextParser ()
argumentEnd = eof <|> void (lookAhead whitespace)

argument :: TextParser String
argument = fmap concat $ someTill fragment argumentEnd

spaces :: TextParser ()
spaces = void $ many whitespace

line :: TextParser [String]
line = spaces *> many (argument <* spaces) <* eof

{- | Split a complete line. Outside quotes, 'Data.Char.isSpace' separates
words. Backslash quotes one character outside single quotes. Everything
between single quotes is literal. A dangling escape or an unclosed quote
fails with a nonempty 'Parser.Message', including after a valid prefix.

The result contains only the arguments present in the input. No shell
expansion, option recognition, number conversion or command execution occurs.

>>> tokenize "demo --text 'two words' --count 3"
Right ["demo","--text","two words","--count","3"]
>>> tokenize "  "
Right []
-}
tokenize :: String -> Either ParseError [String]
tokenize = parseAll line
