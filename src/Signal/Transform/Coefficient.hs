{- | One coefficient of the orthonormal DCT-II of a spatial matrix.
Both operations use logical coordinates, even for transposed crops.
Use "Signal.Transform.DCT2D" for an entire spectrum or a known increment.
-}
module Signal.Transform.Coefficient (
    Frequency (..),
    inBounds,
    coefficientAt,
    modifyCoefficient,
) where

import Algebra.Matrix (frobeniusWith)
import Data.Matrix (Matrix, Shape (..), shape)
import Signal.Transform.DCT2D (addCoefficient, coefficientShift)

{- | Zero-based @(vertical frequency, horizontal frequency)@. The DC
component is @Frequency (0,0)@. A frequency is relative to a shape.
-}
newtype Frequency = Frequency (Int, Int)
    deriving (Eq, Show)

-- | Check each axis independently. No frequency fits an empty axis.
inBounds :: Shape -> Frequency -> Bool
inBounds (Shape (h, w)) (Frequency (u, v)) =
    0 <= u && u < h && 0 <= v && v < w

{- | Read one signed coefficient from spatial samples. Return 'Nothing'
for an invalid frequency. Rectangular and singleton axes are valid.

> coefficientAt (Frequency uv) a ≈ at (dct2 a) (PixelPos uv)

With a unit increment, 'coefficientShift' supplies one DCT basis
as a function of position. 'frobeniusWith' projects the spatial view
onto this basis in O(h*w) time with O(h+w) space for the two vectors.
-}
coefficientAt :: Frequency -> Matrix Double -> Maybe Double
coefficientAt (Frequency uv) m = frobeniusWith m <$> coefficientShift (shape m) uv 1

{- | Apply the function to the /old coefficient/. Return spatial samples
with the same shape, without clipping or byte quantization. All other
coefficients stay unchanged up to floating-point rounding. Return 'Nothing'
on an invalid frequency without evaluating the function.

> modifyCoefficient f id a ≈ Just a
> modifyCoefficient (Frequency uv) (+ d) a ≈ addCoefficient uv d a

The callback returns a target value. The existing @addCoefficient@
accepts an increment. Distinguish those two quantities.
-}
modifyCoefficient :: Frequency -> (Double -> Double) -> Matrix Double -> Maybe (Matrix Double)
modifyCoefficient freq@(Frequency uv) f m = do
    old <- coefficientAt freq m
    let delta = f old - old
    addCoefficient uv delta m
