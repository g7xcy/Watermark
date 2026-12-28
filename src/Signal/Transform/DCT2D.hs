{- | Orthonormal transforms of a logical matrix view. Rectangular shapes,
singleton axes and partial edge blocks are supported. A zero axis leaves
the entire shape unchanged, including the length of the other axis.

Use 'addCoefficient' for a known additive change to one coefficient.
Use 'dct2' to inspect the spectrum or choose changes based on its values.

== Why two one-dimensional passes work

Let @C_n@ denote the orthonormal DCT-II matrix for length @n@.
For a column vector @x@, 'dct' computes @C_n x@. Transposing that
equation gives the same operation on a row vector.

> transpose(C_n x) = transpose(x) transpose(C_n)

Right multiplication acts on each row independently. Left multiplication
acts on each column independently. For a height @h@ and width @w@,

> mapRows dct A = A transpose(C_w)
> mapCols dct B = C_h B

The two passes can run in either order in exact arithmetic by associativity.
Each pass uses the logical axis length, so an edge block needs no padding.
With the direct one-dimensional transforms, a nonempty block takes
O(h w (h + w)) time. No cosine matrix is allocated.
-}
module Signal.Transform.DCT2D (
    dct2,
    idct2,
    addCoefficient,
    coefficientShift,
) where

import Data.Matrix (Matrix, mapCols, mapRows)
import Signal.Transform.DCT (dct, dctBasis, idct)

import qualified Data.Matrix as M
import qualified Data.Vector.Unboxed as V

{- | Two-dimensional DCT-II with the convention of "Signal.Transform.DCT".
For an @h × w@ matrix @X@, the result is @C_h X transpose(C_w)@.
The first pass transforms rows of length @w@, then the second transforms
columns of length @h@. Entry @(u,v)@ uses vertical frequency @u@ and horizontal frequency @v@.
The DC entry of a constant nonempty matrix with value @a@ is @a * sqrt (h*w)@.
-}
dct2 :: Matrix Double -> Matrix Double
dct2 = mapCols dct . mapRows dct

{- | Invert 'dct2' with @transpose(C_h) X C_w@. Preserve the logical
height and width. Negative and above-unit results are valid samples.
The row pass multiplies on the right by @C_w@. The column pass
multiplies on the left by @transpose(C_h)@. Both compositions
recover the original logical values up to floating-point rounding.

> idct2 (dct2 a) ≈ a
> dct2 (idct2 f) ≈ f
-}
idct2 :: Matrix Double -> Matrix Double
idct2 = mapCols idct . mapRows idct

{- | Prepare the spatial offset caused by adding @delta@ to frequency
@(u,v)@, vertical first. An empty shape or invalid frequency gives
'Nothing'. Call the returned function only at in-bounds pixel positions.

> shift(i,j) = delta * C_h[u,i] * C_w[v,j]

By linearity this offset is independent of the original samples. The
closure shares two basis vectors across pixels, using O(h + w) space.
For normalized RGB with fixed Cb and Cr, add this offset to each color
channel before quantization and leave alpha unchanged.
-}
coefficientShift :: M.Shape -> (Int, Int) -> Double -> Maybe (M.PixelPos -> Double)
coefficientShift (M.Shape (h, w)) (u, v) delta = do
    vertical <- dctBasis h u
    horizontal <- dctBasis w v
    pure $ \(M.PixelPos (i, j)) -> delta * (vertical V.! i) * (horizontal V.! j)

{- | Add a fixed increment to one DCT-II coefficient of a spatial matrix.
Return the modified spatial samples without clipping or quantization.
Return 'Nothing' for an out-of-range frequency, including any empty axis.

> dct2 result ≈ dct2 input + delta * E(u,v)

Here E has one at @(u,v)@ and zero elsewhere. This evaluates the update
in O(h w) time without constructing the spectrum. A zero increment
preserves the original view. Floating-point roundoff may differ from
a full transform followed by its inverse.
-}
addCoefficient :: (Int, Int) -> Double -> Matrix Double -> Maybe (Matrix Double)
addCoefficient uv delta input = do
    shiftAt <- coefficientShift (M.shape input) uv delta
    pure $
        if delta == 0
            then input
            else M.generate (M.rows input) (M.cols input) (\p -> M.unsafeAt input p + shiftAt p)
