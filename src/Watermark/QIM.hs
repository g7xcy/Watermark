{- | Binary quantization index modulation for a single signed DCT
coefficient. For a step d, adjacent grid points are d apart. Points
carrying the same bit are 2*d apart.

> Zero: ... -4d  -2d   0   2d   4d ...
> One:  ... -3d   -d   d   3d   5d ...

For both operations, an exact tie selects the larger grid point, including
on the negative half-axis. Work with finite coefficients and a scale where
the normalized index and output are representable and adjacent grid points
are distinguishable. The statements below describe exact arithmetic.
-}
module Watermark.QIM (
    Bit (..),
    Step,
    mkStep,
    stepSize,
    embedBit,
    extractBit,
    fromBool,
    toBool,
) where

-- | Label of an even or odd grid index, respectively.
data Bit = Zero | One
    deriving (Eq, Show)

-- | Positive, finite gap between adjacent indices. Construct with 'mkStep'.
newtype Step = Step Double
    deriving (Eq, Show)

-- | Reject both signed zeros, negative values, infinities and NaN.
mkStep :: Double -> Maybe Step
mkStep d
    | d > 0 && not (isInfinite d) = Just (Step d)
    | otherwise = Nothing

-- | Gap in coefficient units. In particular, this is not a byte value.
stepSize :: Step -> Double
stepSize (Step a) = a

{- | Move the input to the nearest grid point carrying the requested
bit. Return its signed coordinate, with no saturation or byte conversion.

> abs (embedBit s b x - x) <= stepSize s
> embedBit s b (embedBit s b x) == embedBit s b x
> extractBit s (embedBit s b x) == b

At step 0.25, embedding 'One' into 0 selects 0.25. Embedding 'Zero'
into -0.25 selects 0.
-}
embedBit :: Step -> Bit -> Double -> Double
embedBit step bit x =
    fromInteger (nearestGridIndex step bit x) * stepSize step

{- | Decode the label of the nearest point on the entire grid. The
original coefficient is unnecessary. At step 0.25, -0.125 decodes to
'Zero' and 0.125 decodes to 'One'. For any embedded value the label
survives perturbations with absolute magnitude strictly below half a step.
Every input in the stated domain has a label, even on an unmarked image.
-}
extractBit :: Step -> Double -> Bit
extractBit step x =
    let n = nearestIntegerIndex step x
     in if even n then Zero else One

-- delta_b = {(2k+b)*delta, where k is an integer, x is a coefficient, and b is a bit}
nearestGridIndex :: Step -> Bit -> Double -> Integer
nearestGridIndex step bit x =
    let
        b = case bit of
            Zero -> 0
            One -> 1
        position = 0.5 * (x / stepSize step - fromInteger b)
        k = nearestInteger position
     in
        2 * k + b

nearestIntegerIndex :: Step -> Double -> Integer
nearestIntegerIndex step x = nearestInteger (x / stepSize step)

-- k - 0.5 <= x < k + 0.5
nearestInteger :: Double -> Integer
nearestInteger x = f (properFraction x)
    where
        f (a, b)
            | b < (-0.5) = a - 1
            | b < 0.5 = a
            | otherwise = a + 1

fromBool :: Bool -> Bit
fromBool True = One
fromBool False = Zero

toBool :: Bit -> Bool
toBool One = True
toBool Zero = False
