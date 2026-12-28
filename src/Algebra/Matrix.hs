{- | Frobenius products on logical matrix views. Both operations multiply
entries directly, without conjugation. Accumulation uses the element type.
-}
module Algebra.Matrix (
    frobenius,
    frobeniusWith,
) where

import Data.Matrix (Matrix, PixelPos (..), cols, rows, shape, unsafeAt)

import qualified Data.Vector.Unboxed as V

{- | Sum of corresponding entrywise products, with independent logical
coordinates for each view. Return 'Nothing' on different shapes, even
when the two views contain the same number of entries.

>>> import qualified Data.Matrix as M
>>> let a = M.generate 2 2 (\(PixelPos (i, j)) -> 2*i + j + 1)
>>> frobenius a a
Just 30
-}
frobenius :: (Num a, V.Unbox a) => Matrix a -> Matrix a -> Maybe a
frobenius x y
    | shape x /= shape y = Nothing
    | otherwise = Just (frobeniusWith x (unsafeAt y))

{- | Frobenius product with an implicit second matrix. Sample only the
logical coordinates of the first view, in row-major order. For example,
a DCT basis can be supplied as a product of two cosine samples.

> frobeniusWith x f = sum [x[i,j] * f (PixelPos (i,j)) | (i,j) in view]

An empty axis yields zero without evaluating the sampler. The strict
folds need no materialized basis matrix or vector of products.
-}
frobeniusWith :: (Num a, V.Unbox a) => Matrix a -> (PixelPos -> a) -> a
frobeniusWith x sample
    | h == 0 || w == 0 = 0
    | otherwise = foldl' addRow 0 [0 .. h - 1]
    where
        h = rows x
        w = cols x
        addRow acc i = foldl' (addCell i) acc [0 .. w - 1]
        addCell i acc j =
            let p = PixelPos (i, j)
             in acc + unsafeAt x p * sample p
{-# INLINE frobeniusWith #-}
