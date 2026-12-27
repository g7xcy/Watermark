module Watermark.BlockSpec (setup, tests) where

import Control.Monad (forM_)
import Data.BlockView (BlockSize (..))
import qualified Data.Matrix as M
import Data.Maybe (isNothing)
import Signal.Transform.Coefficient (Frequency (..))
import Signal.Transform.DCT2D (dct2, idct2)
import Watermark.Block
import Watermark.QIM
import Watermark.Support

setup :: [Test]
setup =
    [
        ( "BlockConfig / 8x8, (2,3), and non-DC axis frequencies"
        , do
            cfg8 <- config 0.04 (2, 3)
            expect (BlockSize 8 8) (carrierSize cfg8)
            forM_ [(0, 1), (1, 0), (2, 3), (7, 7)] $ \uv -> do
                cfg <- config 0.04 uv
                expect (Frequency uv) (blockFrequency cfg)
                expect 0.04 (stepSize (blockStep cfg))
        )
    ,
        ( "BlockConfig / rejects DC, negatives and out-of-range frequencies"
        , do
            s <- step 0.04
            forM_ [(0, 0), (-1, 2), (0, -1), (0, 8), (8, 0), (maxBound, 0)] $ expect Nothing . mkBlockConfig (BlockSize 8 8) s . Frequency
        )
    ,
        ( "watermark block / 8x8 config rejects incomplete and oversized blocks"
        , do
            cfg <- config 0.04 (2, 3)
            forM_ [(0, 8), (8, 0), (1, 1), (8, 5), (7, 8), (9, 8), (8, 9), (4, 16), (16, 4)] $ \(h, w) -> do
                let x = plane h w
                expect True (isNothing (embedBlock cfg One x))
                expect Nothing (extractBlock cfg x)
        )
    ]

-- Synthesize a known AC value without using either watermark direction.
withAC :: (Int, Int) -> Double -> M.Matrix Double
withAC uv c = idct2 $ M.generate 8 8 $ \(M.PixelPos p) ->
    if p == (0, 0) then 4 else if p == uv then c else 0

tests :: [Test]
tests =
    [
        ( "watermark block / rectangular config and mismatched shape"
        , do
            s <- step 0.0625
            cfg <- require "invalid config" (mkBlockConfig (BlockSize 6 10) s (Frequency (5, 9)))
            let x = plane 6 10
            expect Nothing (extractBlock cfg (M.transpose x))
            expect True (isNothing (embedBlock cfg Zero (plane 8 8)))
            out <- require "rectangular block rejected" (embedBlock cfg One x)
            expect (M.shape x) (M.shape out)
            expect (Just One) (extractBlock cfg out)
        )
    ,
        ( "extractBlock / reads known positive and negative ACs without the writer"
        , do
            forM_ [(2, 3), (3, 2), (0, 7), (6, 0)] $ \uv -> do
                cfg <- config 0.125 uv
                forM_ [(-0.375, One), (-0.25, Zero), (0, Zero), (0.125, One), (0.5, Zero)] $ \(c, b) ->
                    expect (Just b) (extractBlock cfg (withAC uv c))
        )
    ,
        ( "embedBlock / only selected AC changes, mean and other ACs survive"
        , do
            let x = plane 8 8
                source = dct2 x
            forM_ [(2, 3), (3, 2), (0, 7), (6, 0)] $ \uv -> do
                cfg <- config 0.04 uv
                forM_ [Zero, One] $ \b -> do
                    let target = M.generate 8 8 $ \p ->
                            let old = M.unsafeAt source p
                             in if p == M.PixelPos uv then embedBit (blockStep cfg) b old else old
                    out <- require "full block was rejected" (embedBlock cfg b x)
                    expect (M.Shape (8, 8)) (M.shape out)
                    samePlane target (dct2 out)
        )
    ,
        ( "embedBlock / signed values survive outside the display range"
        , do
            cfg <- config 0.125 (2, 3)
            forM_ [-0.5, 1.5] $ \offset -> do
                let x = M.mapMatrix (+ offset) (withAC (2, 3) 0.17)
                    target = M.mapMatrix (+ offset) (withAC (2, 3) 0.125)
                out <- require "missing output" (embedBlock cfg One x)
                samePlane target out
        )
    ,
        ( "watermark block / overwrite on a transposed crop and decode without original"
        , do
            x <- require "invalid test crop" (M.subMatrix (M.PixelPos (2, 3)) (M.Shape (8, 8)) (M.transpose (plane 12 10)))
            cfg <- config 0.0625 (1, 4)
            marked <- require "first write failed" (embedBlock cfg One x)
            expect (Just One) (extractBlock cfg marked)
            overwritten <- require "second write failed" (embedBlock cfg Zero marked)
            expect (Just Zero) (extractBlock cfg overwritten)
            twice <- require "repeated write failed" (embedBlock cfg Zero overwritten)
            samePlane overwritten twice
        )
    ]
