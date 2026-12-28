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

{- | Reuse a memoizer by translating keys to cache indices. If @encode k@
returns @Just i@, the caller must ensure @decode i == k@. This law
only applies to keys that the encoder accepts.

A rejected key goes directly to the original function. For a grid,
reject an invalid column before flattening so that it cannot alias
the first column of the next row.
-}
adaptMemoizer
    :: (k -> Maybe i)
    -- ^ Encode a key, returning 'Nothing' to bypass the cache.
    -> (i -> k)
    -- ^ Recover the original key for an accepted index.
    -> Memoizer i a
    -- ^ Memoization strategy for the index type.
    -> Memoizer k a
    -- ^ Memoization strategy for the original key type.
adaptMemoizer encode decode memo f =
    let cached = memo (f . decode)
     in \k -> maybe (f k) cached (encode k)
