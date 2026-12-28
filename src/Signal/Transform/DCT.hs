{- | Orthonormal one-dimensional discrete cosine transforms. Use 'dct'
to express samples as frequency coefficients and 'idct' to recover samples.
Both preserve length and perform no level shifting, padding, clipping or
quantization.

== Reading the matrix

For length @N > 0@, let @i@ index sample positions and @k@ index
frequencies. Both run from @0@ to @N - 1@. Row @k@ of the transform
matrix is a unit vector sampled from one cosine.

> C[k,i] = alpha N k * basis N k i
> basis N k i = cos (pi / N * (i + 1/2) * k)
> alpha N 0 = 1 / sqrt N
> alpha N k = sqrt (2 / N)    for k > 0

The rows are mutually orthogonal, so the inverse is the transpose.
Writing @x@ for samples and @X@ for coefficients gives

> X = C x
> x = transpose(C) X

'V.generate' selects the output index. Each 'dotWith' computes one
inner product, reading a row of @C@ for 'dct' or a column for 'idct'.
Neither operation builds the matrix. Each takes O(N²) time.

== Laws and boundary cases

In exact arithmetic, both compositions are the identity and the sum
of squared entries is preserved.

> idct . dct = id
> dct . idct = id
> energy (dct xs) = energy xs
>   where energy = V.sum . V.map (\x -> x * x)

Allow for rounding when comparing 'Double' values. An empty vector
produces no output indices, so no division by zero is evaluated.
Both transforms leave a singleton unchanged.
-}
module Signal.Transform.DCT (
    dct,
    idct,
    dctBasis,
) where

import Algebra.Vector (dotWith)

import qualified Data.Vector.Unboxed as V

{- | Orthonormal DCT-II. Fix frequency @k@ and sum over positions @i@.
All entries in row @k@ share one scale, so the multiplication by
@alpha N k@ can happen after the fold.

> X[k] = alpha N k * sum_i (x[i] * basis N k i)

The DC coefficient @X[0]@ equals the sample mean times @sqrt N@.
A constant input has no other components in exact arithmetic.

> dct (V.replicate 4 3)  ≈  V.fromList [6, 0, 0, 0]
-}
dct :: V.Vector Double -> V.Vector Double
dct x =
    let
        n = V.length x
        doubleN = fromIntegral n
        coefficient k = alpha doubleN k * dotWith x (basis doubleN k)
     in
        V.generate n coefficient

{- | Orthonormal DCT-III. Fix position @i@ and sum over frequencies @k@.
The scale still belongs to frequency @k@. A column of @C@ contains
the DC term and, for @N > 1@, terms with a different scale. Scale
each input coefficient once, then share it across all output samples.

> x[i] = sum_k (alpha N k * X[k] * basis N k i)

For example, the DC basis is constant. With four samples, a DC
coefficient of 6 contributes @6 / sqrt 4 = 3@ to every position.

>>> V.toList (idct (V.fromList [6, 0, 0, 0]))
[3.0,3.0,3.0,3.0]
-}
idct :: V.Vector Double -> V.Vector Double
idct x =
    let
        n = V.length x
        size = fromIntegral n
        scaled = V.imap (\k xk -> alpha size k * xk) x
        coefficient i = dotWith scaled (\k -> basis size k i)
     in
        V.generate n coefficient

{- | Reciprocal length of cosine row k. The first argument is the
positive sample count converted to Double.
-}
alpha :: Double -> Int -> Double
alpha n 0 = 1 / sqrt n
alpha n _ = sqrt (2 / n)

{- | Unscaled cosine for length N, frequency k and position i, in that
order. Both transforms use the same argument order.
-}
basis :: Double -> Int -> Int -> Double
basis n k i = cos (pi / n * (fromIntegral i + 0.5) * fromIntegral k)

{- | Row @k@ of the orthonormal DCT-II matrix for length @n@.
Return 'Nothing' unless @0 <= k < n@. This is the signal obtained by
inverting a unit coefficient at frequency @k@.
-}
dctBasis :: Int -> Int -> Maybe (V.Vector Double)
dctBasis n k
    | k < 0 || k >= n = Nothing
    | otherwise = Just (V.generate n (\i -> scale * basis size k i))
    where
        size = fromIntegral n
        scale = alpha size k
