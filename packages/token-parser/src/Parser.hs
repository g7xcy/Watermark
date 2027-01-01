{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE InstanceSigs #-}
{-# LANGUAGE ScopedTypeVariables #-}

-- | A pure parser over a list of tokens. A failure may carry a diagnostic.
module Parser (
    ParseError (..),
    Parser (..),
    ArgumentParser,
    TextParser,
    token,
    satisfy,
    between,
    someTill,
    manyTill,
    lookAhead,
    literal,
    eof,
    integer,
    parseAll,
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
import Data.Function (fix)
import Data.Functor (void)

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

-- | Each element returned by 'System.Environment.getArgs' is one token.
type ArgumentParser = Parser String

-- | Each character is one token.
type TextParser = Parser Char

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
satisfy :: forall t. (t -> Bool) -> Parser t t
satisfy p = token >>= \x -> x <$ guard (p x)

between :: (Applicative f) => f open -> f close -> f a -> f a
between open close a = open *> a <* close

manyTill :: (Alternative f) => f a -> f end -> f [a]
manyTill p end = ([] <$ end) <|> someTill p end

someTill :: (Alternative f) => f a -> f end -> f [a]
someTill f end = liftA2 (:) f $ manyTill f end

lookAhead :: Parser t a -> Parser t a
lookAhead parser = Parser $ \xs -> (xs <$) <$> (runParser parser xs)

{- | Consume exactly one matching token and discard its value.
The earlier @token >>= guard . (== expected)@ makes the same check.

> (== expected)         :: t -> Bool
> satisfy (== expected) :: Parser t t
> void                  :: Functor f => f a -> f ()
-}
literal :: (Eq t) => t -> Parser t ()
literal expected = void $ satisfy (== expected)

{- | Succeed only at the end of the input.
guard :: Bool -> Either ParseError ()
guard (null xs) :: Either ParseError ()
(<$) :: Functor f => a -> f b -> f a
(<$) changes the value in the functor and do nothing
-}
eof :: Parser t ()
eof = Parser $ \xs -> ((), xs) <$ guard (null xs)

{- | Read one argument. The intended syntax is @-?[0-9]+@ within 'Int' bounds.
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
-}

-- token :: Parser String String
-- (>>=) :: Parser String String -> (String -> Parser String Int) -> Parser String Int
-- f :: String -> Parser String Int
integer :: ArgumentParser Int
integer = token >>= (maybe empty pure . stringToInt)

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
(>=>) :: Monad m => (a -> m b) -> (b -> m c) -> a -> m c
next :: a -> Parser t b
runParser . next :: a -> [t] -> Either ParseError (b, [t])
uncurry (runParser . next) :: (a, [t]) -> Either ParseError (b, [t])
parser :: Parser t a
runParser parser :: [t] -> Either ParseError (a, [t])
[t] => a, Either ParseError => m, (a, [t]) => b, (b, [t]) => c
parser >>= next = Parser $ (runParser parser) >=> uncurry (runParser . next)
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
