module Watermark.PlanSpec (tests) where

import Control.Monad (forM_)
import Data.BlockView (BlockSize (..))
import Data.Matrix (Shape (..))
import Signal.Transform.Coefficient (Frequency (..))
import Watermark.Block
import Watermark.Plan
import Watermark.QIM (stepSize)
import Watermark.Support

tests :: [Test]
tests =
    [
        ( "manual / coefficient step does not change capacity"
        , do
            forM_ [0.005, 0.04, 0.08] $ \d -> do
                s <- step d
                p <- either (fail . show) pure (planWith (BlockSize 8 8) s 5 (Shape (19, 26)))
                expect 6 (capacity p)
                expect 5 (bitCount p)
                expect (Frequency (2, 3)) (blockFrequency (planConfig p))
                expect d (stepSize (blockStep (planConfig p)))
        )
    ,
        ( "manual / rectangular blocks and explicitly selected AC"
        , do
            s <- step 0.03
            let size = BlockSize 4 12
            p <- either (fail . show) pure (planWith size s 8 (Shape (19, 26)))
            expect 8 (capacity p)
            expect (Frequency (1, 4)) (blockFrequency (planConfig p))
            cfg <- require "bad rectangular config" (mkBlockConfig size s (Frequency (3, 11)))
            q <- either (fail . show) pure (planFor cfg 8 (Shape (19, 26)))
            expect cfg (planConfig q)
        )
    ,
        ( "manual / rejects invalid sizes, image area overflow and negative lengths"
        , do
            s <- step 0.04
            forM_ [BlockSize 0 8, BlockSize 8 (-1), BlockSize 1 1, BlockSize maxBound 2] $ \size ->
                expect (Left (InvalidCarrier size)) (planWith size s 1 (Shape (8, 8)))
            forM_ [Shape (-1, 3), Shape (maxBound, 2)] $ \hw ->
                expect (Left (InvalidGeometry hw)) (planAuto 1 hw)
            expect (Left (InvalidBitCount (-1))) (planAuto (-1) (Shape (8, 8)))
        )
    ,
        ( "auto / largest fitting preset, including exact capacity boundaries"
        , do
            forM_ [(1, 16, 1, (4, 6)), (2, 8, 6, (2, 3)), (6, 8, 6, (2, 3)), (7, 4, 24, (1, 1)), (24, 4, 24, (1, 1))] $
                \(n, side, room, uv) -> do
                    p <- either (fail . show) pure (planAuto n (Shape (19, 26)))
                    let cfg = planConfig p
                    expect (BlockSize side side) (carrierSize cfg)
                    expect (Frequency uv) (blockFrequency cfg)
                    expect room (capacity p)
                    expect n (bitCount p)
                    near "RMS bound" 0.005 (stepSize (blockStep cfg) / fromIntegral side)
        )
    ,
        ( "plan / no partial blocks or silent truncation"
        , do
            s <- step 0.04
            expect (Left (InsufficientCapacity 7 6)) (planWith (BlockSize 8 8) s 7 (Shape (19, 26)))
            expect (Left (InsufficientCapacity 25 24)) (planAuto 25 (Shape (19, 26)))
            expect (Left (InsufficientCapacity 1 0)) (planAuto 1 (Shape (3, 200)))
            expect (Right 0) (capacity <$> planAuto 0 (Shape (0, 12)))
        )
    ]
