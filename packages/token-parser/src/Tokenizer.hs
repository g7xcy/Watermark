{- | Split raw command text into arguments. A caller that already has
individual arguments can pass them directly to 'Parser.parseAll'.
-}
module Tokenizer (
    escaped,
    argument,
    tokenize,
) where

import Parser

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
escaped = error "TODO: Tokenizer.escaped"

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
argument :: TextParser String
argument = error "TODO: Tokenizer.argument"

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
tokenize _input = error "TODO: Tokenizer.tokenize"
