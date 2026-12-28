{- | One bit per complete spatial luma block. The caller retains the
chroma and alpha planes. A partial block contributes no bit and must
be copied unchanged by the caller when reassembling an image.
-}
module Watermark.Block (
    BlockConfig,
    mkBlockConfig,
    carrierSize,
    blockStep,
    blockFrequency,
    embedBlock,
    extractBlock,
) where

import Data.BlockView (BlockSize (..))
import Data.Matrix (Matrix, Shape (..), shape)
import Signal.Transform.Coefficient (Frequency (..), coefficientAt, inBounds, modifyCoefficient)
import Watermark.QIM (Bit, Step, embedBit, extractBit)

-- | Validated block dimensions, step and AC location shared by both sides.
data BlockConfig = BlockConfig !BlockSize !Step !Frequency
    deriving (Eq, Show)

extent :: BlockSize -> Shape
extent (BlockSize h w) = Shape (h, w)

{- | Reject nonpositive or overflowing dimensions, DC and out-of-range
frequencies. AC frequencies on either axis, such as @(0,3)@, are valid.
-}
mkBlockConfig :: BlockSize -> Step -> Frequency -> Maybe BlockConfig
mkBlockConfig size@(BlockSize h w) s f
    | not (inBounds (extent size) f) = Nothing
    | toInteger h * toInteger w > toInteger (maxBound :: Int) = Nothing
    | f == Frequency (0, 0) = Nothing
    | otherwise = Just (BlockConfig size s f)

-- | Nominal extent of one complete carrier.
carrierSize :: BlockConfig -> BlockSize
carrierSize (BlockConfig size _ _) = size

-- | QIM step in coefficient units.
blockStep :: BlockConfig -> Step
blockStep (BlockConfig _ s _) = s

-- | Selected non-DC frequency.
blockFrequency :: BlockConfig -> Frequency
blockFrequency (BlockConfig _ _ f) = f

{- | Replace one AC coefficient using the given bit. Return a spatial
block of the same shape, allowing values outside [0,1]. Preserve the
mean and all other coefficients up to roundoff. Reject any other shape
with 'Nothing', even if the frequency would fit.
-}
embedBlock :: BlockConfig -> Bit -> Matrix Double -> Maybe (Matrix Double)
embedBlock config bit samples
    | shape samples /= extent (carrierSize config) = Nothing
    | otherwise = modifyCoefficient (blockFrequency config) (embedBit (blockStep config) bit) samples

{- | Decode a complete spatial block. Return 'Nothing' for a shape
mismatch. A decoded bit alone is not evidence of a watermark.

> embedBlock config b a >>= extractBlock config  -- Just b on a full block
-}
extractBlock :: BlockConfig -> Matrix Double -> Maybe Bit
extractBlock config samples
    | shape samples /= extent (carrierSize config) = Nothing
    | otherwise =
        let
            extractFromCoefficient :: Double -> Bit
            extractFromCoefficient = extractBit (blockStep config)
            coefficient :: Maybe Double
            coefficient = coefficientAt (blockFrequency config) samples
         in
            fmap extractFromCoefficient coefficient
