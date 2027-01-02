{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE InstanceSigs #-}
{-# LANGUAGE ScopedTypeVariables #-}

-- | A pure parser over a list of tokens. A failure may carry a diagnostic.
module Parser (
    -- * Types and runners
    Parser (..),
    ParseError (..),
    TextParser,
    TokenParser,
    ArgumentParser,
    parseAll,

    -- * Reading tokens
    token,
    satisfy,
    literal,
    eof,
    lookAhead,

    -- * Combining parsers
    between,
    manyTill,
    someTill,

    -- * Command-line arguments
    Token (..),
    fromArgs,
    tokenInteger,
    positiveInt,
    integer,
) where

import Control.Applicative (Alternative (..))
import Control.Monad (
    foldM,
    guard,
    (>=>),
 )
import Data.Char (
    digitToInt,
    isDigit,
 )
import Data.Functor (void)
import Parser.Combinator (between, ensure, manyTill, someTill)
import Parser.Token (Token (..), fromArgs)

{- | 'Empty' has no diagnostic. 'Message' carries an explicit diagnostic,
including the literal text @"empty"@. Combining failures must be associative
with 'Empty' as the identity on either side. Two nonempty diagnostics must
leave a nonempty diagnostic. The choice of wording is up to the instance.
-}
data ParseError = Empty | Message String
    deriving (Eq, Show)

instance Semigroup ParseError where
    (<>) :: ParseError -> ParseError -> ParseError
    left <> right = if left == Empty then right else left

instance Monoid ParseError where
    mempty :: ParseError
    mempty = Empty

instance Alternative (Either ParseError) where
    empty :: Either ParseError a
    empty = Left mempty

    (<|>) :: Either ParseError a -> Either ParseError a -> Either ParseError a
    Right v <|> _ = Right v
    Left _ <|> Right v = Right v
    Left err1 <|> Left err2 = Left $ err1 <> err2

-- | On success, return the result and the unconsumed suffix, in that order.
newtype Parser t a = Parser {runParser :: [t] -> Either ParseError (a, [t])}

-- | Parse a line of text one character at a time.
type TextParser = Parser Char

-- | Parse a stream of whole arguments from the tokenizer or 'fromArgs'.
type TokenParser = Parser Token

-- | Parse a list of strings directly. Kept for callers of 'integer'.
type ArgumentParser = Parser String

{- | Preserve parser failures and reject any unconsumed tokens.

The original implementation checked the remaining input inside 'Either'.

> parseAll parser input =
>     runParser parser input >>= \(x, xs) ->
>         if null xs then pure x else empty

Here @f@ is the continuation passed to @(>>=)@.

> runParser parser input :: Either ParseError (a, [t])
> f :: (a, [t]) -> Either ParseError a
> runParser parser input >>= f :: Either ParseError a

The current implementation delegates the same check to 'eof'. The parser
@parser <* eof@ keeps the value @x@ if the suffix is empty. Otherwise
'eof' fails with @Left Empty@. On success, @fmap fst@ drops the suffix.
-}
parseAll :: Parser t a -> [t] -> Either ParseError a
parseAll parser = fmap fst . runParser (parser <* eof)

-- | Consume and return one token. Fail at end of input.
token :: Parser t t
token = Parser f
    where
        f [] = Left $ Message "Empty Input"
        f (x : rest) = Right (x, rest)

{- | Consume one token and return it if the predicate holds. A mismatch
fails with 'Empty'. At end of input, preserve the failure of 'token'.

The predicate sees only the first token. In @x <$ guard (p x)@, the guard
checks the predicate and @(<$)@ restores the value on success. A second
branch of @(<|>)@ can still try the original input on failure.

>>> runParser (satisfy even) [2, 3, 4]
Right (2,[3,4])
>>> runParser (satisfy even) [3, 4]
Left Empty
-}
satisfy :: (t -> Bool) -> Parser t t
satisfy p = ensure p token

{- | Consume exactly one matching token and discard its value.
The earlier @token >>= guard . (== expected)@ makes the same check.

> (== expected)         :: t -> Bool
> satisfy (== expected) :: Parser t t
> void                  :: Functor f => f a -> f ()
-}
literal :: (Eq t) => t -> Parser t ()
literal expected = void $ satisfy (== expected)

{- | Succeed at the end of input. Any remaining token gives @Left Empty@.

> guard (null xs) :: Either ParseError ()
> (<$) :: Functor f => a -> f b -> f a

Replacing a success value with @((), xs)@ preserves a failed guard.
-}
eof :: Parser t ()
eof = Parser $ \xs -> ((), xs) <$ guard (null xs)

{- | Keep the parsed value and restore the original input on success.
Propagate failures unchanged. A successful lookahead never advances
the input, so it can test a delimiter but cannot be repeated on its own.

>>> runParser (lookAhead (literal 'a' *> token)) "abc"
Right ('b',"abc")
-}
lookAhead :: Parser t a -> Parser t a
lookAhead parser = Parser $ \xs -> (xs <$) <$> runParser parser xs

{- | Interpret one 'Token' as a signed decimal 'Int' in the current grammar.
The same input can be read as text with @lexeme <$> token@. Positivity
constraints belong to the caller.

>>> parseAll tokenInteger [Token "003"]
Right 3
>>> parseAll (lexeme <$> token) [Token "003"]
Right "003"
-}
tokenInteger :: TokenParser Int
tokenInteger = integerFrom (lexeme <$> token)

positiveInt :: TokenParser Int
positiveInt = ensure (> 0) tokenInteger

{- | Read one string. The intended syntax is @-?[0-9]+@ within 'Int' bounds.
Command-specific checks such as a positive repetition count belong to the caller.

Only 'token' consumes input. The result of @stringToInt@ selects the
next parser via @maybe empty pure@.

* @Just n@ selects @pure n@, which returns the decoded value and leaves
  all remaining arguments untouched.
* @Nothing@ selects 'empty', which fails silently with @Left Empty@.

If the input is empty, 'token' fails before conversion is attempted.

>>> runParser integer ["42", "--fill"]
Right (42,["--fill"])
>>> runParser integer ["abc", "--fill"]
Left Empty

For 'integer', the bind inside @integerFrom@ specializes to these types.

> token :: Parser String String
> (>>=) :: Parser String String -> (String -> Parser String Int) -> Parser String Int
> maybe empty pure . stringToInt :: String -> Parser String Int
-}
integer :: ArgumentParser Int
integer = integerFrom token

-- Keep both input representations on the same bounded decimal conversion.
integerFrom :: Parser t String -> Parser t Int
integerFrom readText = readText >>= (maybe empty pure . stringToInt)

-- | Transform the parsed value while retaining its suffix.
instance Functor (Parser t) where
    fmap :: (a -> b) -> Parser t a -> Parser t b
    fmap f parser = Parser g
        where
            g xs = case runParser parser xs of
                Left s -> Left s
                Right (result, rest) -> Right (f result, rest)

{- | @pure x@ succeeds immediately with @x@ on any input. It returns the
entire input unchanged, even when there are no tokens left.

>>> runParser (pure 42 :: ArgumentParser Int) ["--fill"]
Right (42,["--fill"])

@<*>@ applies parsers from left to right.
-}
instance Applicative (Parser t) where
    pure :: a -> Parser t a
    pure value = Parser $ \x -> Right (value, x)

    (<*>) :: Parser t (a -> b) -> Parser t a -> Parser t b
    functionParser <*> argumentParser = Parser f
        where
            f xs =
                do
                    (func, rest) <- runParser functionParser xs
                    (arg, rest') <- runParser argumentParser rest
                    return (func arg, rest')

{- | Choose the next parser using the first result and continue on its suffix.

Kleisli composition in @Either ParseError@ gives the same implementation.
Use 'uncurry' to pass the value and the suffix to the second step.

> (>=>) :: Monad m => (a -> m b) -> (b -> m c) -> a -> m c
> parser :: Parser t a
> next :: a -> Parser t b
> runParser parser :: [t] -> Either ParseError (a, [t])
> runParser . next :: a -> [t] -> Either ParseError (b, [t])
> uncurry (runParser . next) :: (a, [t]) -> Either ParseError (b, [t])
>
> parser >>= next = Parser $ runParser parser >=> uncurry (runParser . next)
-}
instance Monad (Parser t) where
    (>>=) :: Parser t a -> (a -> Parser t b) -> Parser t b
    parser >>= next = Parser f
        where
            f xs =
                do
                    (v, rest) <- runParser parser xs
                    runParser (next v) rest

{- | 'empty' fails on every input, including @[]@. It reads no tokens and
contributes no diagnostic when combined with another failure.

>>> runParser (empty :: ArgumentParser Int) ["--fill"]
Left Empty

Prefer the first success. On failure, retry the other branch on the
original input. If both fail, combine their errors in branch order with
'<>'. Only repeat parsers that consume input on every success.
-}
instance Alternative (Parser t) where
    empty :: Parser t a
    -- Here 'pure' builds a constant function and the inner 'empty'
    -- is the silent failure of Either ParseError.
    empty = Parser $ pure empty

    (<|>) :: Parser t a -> Parser t a -> Parser t a
    Parser left <|> Parser right = Parser $ liftA2 (<|>) left right

stringToInt :: String -> Maybe Int
stringToInt [] = Nothing
stringToInt ['-'] = Nothing
stringToInt ('-' : s) = stringToUnsigned s >>= toBoundedInt . negate
stringToInt xs = (stringToUnsigned >=> toBoundedInt) xs

toBoundedInt :: Integer -> Maybe Int
toBoundedInt x
    | x > toInteger (maxBound :: Int) || x < toInteger (minBound :: Int) = Nothing
    | otherwise = Just $ fromInteger x

stringToUnsigned :: String -> Maybe Integer
stringToUnsigned = foldM step 0
    where
        step :: Integer -> Char -> Maybe Integer
        step acc c
            | isDigit c = Just $ acc * 10 + (toInteger . digitToInt) c
            | otherwise = Nothing
