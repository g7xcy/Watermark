-- | Combinators independent of the token stream and error representation.
module Parser.Combinator (
    ensure,
    between,
    manyTill,
    someTill,
) where

import Control.Applicative (Alternative (..))
import Control.Monad (guard)

ensure :: (Alternative m, Monad m) => (a -> Bool) -> m a -> m a
ensure p m = m >>= \x -> x <$ guard (p x)

-- | Run the opening parser, the body and the closing parser. Keep the body.
between :: (Applicative f) => f open -> f close -> f a -> f a
between open close a = open *> a <* close

{- | Try the end before each item. For a left-biased parser the first
successful end stops the loop, consuming the delimiter and discarding
its value. Use lookahead for a delimiter that should stay in the suffix.
Each successful item must advance the input.
-}
manyTill :: (Alternative f) => f a -> f end -> f [a]
manyTill p end = ([] <$ end) <|> someTill p end

{- | Require one item, then continue with 'manyTill'. The first item
gets the first attempt even when the end could match the same token.
-}
someTill :: (Alternative f) => f a -> f end -> f [a]
someTill f end = liftA2 (:) f $ manyTill f end
