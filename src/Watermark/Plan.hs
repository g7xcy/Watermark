{- | Select one bit per complete block before processing any pixels.
The manual and automatic policies produce the same read-back parameters.
A plan retains geometry, configuration and length, never message bits.
-}
module Watermark.Plan (
    Plan,
    PlanError (..),
    planWith,
    planAuto,
    planFor,
    planShape,
    planConfig,
    bitCount,
    capacity,
) where

import Data.BlockView (BlockSize (..))
import Data.Matrix (Shape (..))
import Signal.Transform.Coefficient (Frequency (..))
import Watermark.Block (BlockConfig, carrierSize, mkBlockConfig)
import Watermark.QIM (Step, mkStep)

{- | A checked plan for an image with known dimensions. Use 'planWith',
'planFor' or 'planAuto' to construct it. Keep it for extraction.
-}
data Plan = Plan !Shape !BlockConfig !Int !Int
    deriving (Eq, Show)

{- | Fail before writing any pixels. The last constructor carries the
requested bit count followed by the maximum available bit count.
-}
data PlanError
    = InvalidGeometry Shape
    | InvalidBitCount Int
    | InvalidCarrier BlockSize
    | InsufficientCapacity Int Int
    deriving (Eq, Show)

-- | Expected image height and width.
planShape :: Plan -> Shape
planShape (Plan hw _ _ _) = hw

-- | Actual block size, frequency and step used by the encoder.
planConfig :: Plan -> BlockConfig
planConfig (Plan _ cfg _ _) = cfg

-- | How many full blocks carry data, in row-major order.
bitCount :: Plan -> Int
bitCount (Plan _ _ n _) = n

-- | Number of available full blocks. Excludes partial edges.
capacity :: Plan -> Int
capacity (Plan _ _ _ n) = n

{- | Use an explicitly chosen AC frequency. Empty messages are valid.
Reject negative dimensions and sizes whose pixel count overflows Int.
-}
planFor :: BlockConfig -> Int -> Shape -> Either PlanError Plan
planFor cfg count hw@(Shape (h, w))
    | h < 0 || w < 0 || toInteger h * toInteger w > toInteger (maxBound :: Int) =
        Left (InvalidGeometry hw)
    | count < 0 = Left (InvalidBitCount count)
    | count > available = Left (InsufficientCapacity count available)
    | otherwise = Right (Plan hw cfg count available)
    where
        BlockSize bh bw = carrierSize cfg
        available = (h `div` bh) * (w `div` bw)

{- | Manual size and step. Choose a comparable position on each DCT grid:
floor(h/4), floor(3w/8). If this would select DC, use the first
available horizontal or vertical AC. A 1 by 1 carrier has only DC.
For a custom coordinate pass a validated config to 'planFor'.
-}
planWith :: BlockSize -> Step -> Int -> Shape -> Either PlanError Plan
planWith size@(BlockSize h w) s count hw = do
    cfg <- maybe (Left (InvalidCarrier size)) Right (mkBlockConfig size s frequency)
    planFor cfg count hw
    where
        uv = (h `div` 4, fromInteger (3 * toInteger w `div` 8))
        frequency = Frequency $ case uv of
            (0, 0) | w > 1 -> (0, 1)
            (0, 0) -> (1, 0)
            _ -> uv

{- | Try square sizes 16, 8 and 4 in that order. The first fit wins.
For side n choose d = n / 200. For one orthonormal AC edit this keeps
the pre-quantization per-block RMS bound d/n at 0.005. These presets
are teaching examples, with no guarantee under clipping, compression
or resampling. No message is truncated to fit.
-}
planAuto :: Int -> Shape -> Either PlanError Plan
planAuto count hw = choose [16, 8, 4]
    where
        choose [] = Left (InsufficientCapacity count 0)
        choose (n : ns) = do
            let size = BlockSize n n
            s <- maybe (Left (InvalidCarrier size)) Right (mkStep (fromIntegral n / 200))
            case planWith size s count hw of
                Left (InsufficientCapacity _ _) | not (null ns) -> choose ns
                result -> result
