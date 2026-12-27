{- | Bilinear products of real-valued unboxed vectors. The operations
multiply values directly, without complex conjugation or widening.
-}
module Algebra.Vector (
    dot,
    dotWith,
) where

import qualified Data.Vector.Unboxed as V

{- | Inner product of two equally long vectors. Check lengths before
combining entries, since a zip would silently discard a longer tail.
Two empty vectors have product @Just 0@.

>>> dot (V.fromList [1, 2, 3 :: Int]) (V.fromList [4, 5, 6])
Just 32
-}
dot :: (Num a, V.Unbox a) => V.Vector a -> V.Vector a -> Maybe a
dot x y
    | V.length x /= V.length y = Nothing
    | otherwise = Just (V.sum (V.zipWith (*) x y))

{- | Inner product with a vector given by its zero-based index function.
Only indices of the first vector are requested. An empty vector yields
zero without calling the function. No second vector is allocated.

> dotWith x f = sum [x ! i * f i | i <- [0 .. length x - 1]]
-}
dotWith :: (Num a, V.Unbox a) => V.Vector a -> (Int -> a) -> a
dotWith x f = V.ifoldr' (\i xi acc -> xi * f i + acc) 0 x
{-# INLINE dotWith #-}
