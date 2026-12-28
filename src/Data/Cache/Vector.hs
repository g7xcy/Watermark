{- | Dense, finite memo tables. Use a boxed vector so elements can remain lazy.
The first in-range lookup can allocate all slots. Only demanded values
should be evaluated. Retain the wrapped function to retain its table.
-}
module Data.Cache.Vector (
    vectorCache,
    gridCache,
) where

import Data.BlockView (BlockPos (..), GridShape (..))
import Data.Cache.Memoizer (Memoizer, adaptMemoizer)

import qualified Data.Vector as V

{- | Share the value for each index in @[0,n)@. For other keys, including
every key when n is nonpositive, call the supplied function directly.
-}
vectorCache :: Int -> Memoizer Int a
vectorCache n f =
    let v = V.generate n f
     in \k -> if k < 0 || k >= n then f k else (V.!) v k

{- | Memoize a zero-based @(row, column)@ inside the given @(rows, columns)@.
Check both coordinates before flattening. Out-of-range keys, empty grids
and grids whose area overflows Int bypass the cache.
-}
gridCache :: GridShape -> Memoizer BlockPos a
gridCache (GridShape (r, c)) f
    | r <= 0 || c <= 0 = f
    | toInteger r * toInteger c > toInteger (maxBound :: Int) = f
    | otherwise = adaptMemoizer encode decode (vectorCache (r * c)) f
    where
        decode k = BlockPos (divMod k c)
        encode (BlockPos (i, j))
            | i < 0 || j < 0 = Nothing
            | i >= r || j >= c = Nothing
            | otherwise = Just (i * c + j)
