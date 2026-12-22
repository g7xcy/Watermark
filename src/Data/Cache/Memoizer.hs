{- | Pure memoization. A memoizer may change sharing, never the result at a key.
Bind the wrapped function once and reuse it for the lifetime of the cache.
-}
module Data.Cache.Memoizer (
    adaptMemoizer,
    Memoizer,
    noCache,
) where

-- | For every supported key k, @memo f k@ must have the same value as @f k@.
type Memoizer k a = (k -> a) -> k -> a

-- | Pass through the original function without allocating a table.
noCache :: Memoizer k a
noCache = id

adaptMemoizer :: (k -> Maybe i) -> (i -> k) -> Memoizer i a -> Memoizer k a
adaptMemoizer encode decode memo f =
    let cached = memo (f . decode)
     in \k -> maybe (f k) cached (encode k)
