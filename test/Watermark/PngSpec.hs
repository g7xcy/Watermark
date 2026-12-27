module Watermark.PngSpec (setup, tests) where

import Control.Monad (forM_, unless)
import Data.BlockView (BlockSize (..))
import Data.Color (RGB (..), WithAlpha (..), YCbCr (..))
import qualified Data.Image as I
import qualified Data.Matrix as M
import IO.IO (readRGBA8, writePngRGBA8)
import Image.ColorSpace (rgbToYCbCr)
import Image.Quantization (normalize8, quantize8)
import ImageIOSpec (withImageFile)
import Signal.Transform.DCT2D (addCoefficient, dct2)
import Watermark.Block (carrierSize)
import Watermark.Embedding
import Watermark.Plan
import Watermark.QIM (Bit (..))
import Watermark.Support

png :: Picture -> IO Picture
png img = withImageFile "watermark-bit.png" $ \path -> do
    writePngRGBA8 path img
    readRGBA8 path >>= either fail pure

-- Measure the byte boundary independently of the six exercises.
shiftGrey :: Double -> IO Picture
shiftGrey d = do
    let grey = M.generate 8 8 (const (normalize8 128))
    adjusted <- require "invalid frequency" (addCoefficient (2, 3) d grey)
    let g = M.mapMatrix quantize8 adjusted
    rgba <- require "invalid grey channels" (I.fromChannels (WithAlpha (RGB g g g) (M.generate 8 8 (const 255))))
    png rgba

-- RGB headroom avoids clipping. Alpha includes zero and intermediate bytes.
picture :: Int -> Int -> Picture
picture h w = I.generateImage h w (WithAlpha (RGB (sample 3) (sample 7) (sample 13)) opacity)
  where
    sample k (i, j) = fromIntegral (70 + (k * i + 17 * j + i * j + 3 * k) `mod` 110)
    opacity (i, j) = fromIntegral ((31 * i + j) `mod` 256)

setup :: [Test]
setup =
    [
        ( "8-bit storage / a 0.005 shift disappears before PNG encoding"
        , do
            out <- shiftGrey 0.005
            forM_ (colorChannels (I.channels out)) $ expect (replicate 64 128) . M.toList
        )
    ,
        ( "8-bit storage / a 0.04 shift survives PNG readback"
        , do
            out <- shiftGrey 0.04
            let y = luma (I.channels (I.mapPixel (rgbToYCbCr . fmap normalize8 . colorChannels) out))
                c = M.unsafeAt (dct2 y) (M.PixelPos (2, 3))
            unless (0.037 < c && c < 0.038) (fail ("unexpected coefficient " ++ show c))
        )
    ,
        ( "embedding / preflight rejects excess bits and wrong readback shape"
        , do
            s <- step 0.04
            let original = picture 19 26
            expect (Left (PlanningFailed (InsufficientCapacity 7 6))) (snd <$> embedWith (BlockSize 8 8) s (replicate 7 One) original)
            expect (Left (PlanningFailed (InsufficientCapacity 25 24))) (snd <$> embed (replicate 25 Zero) original)
            p <- either (fail . show) pure (planAuto 1 (M.Shape (26, 19)))
            expect (Left (ShapeMismatch (M.Shape (26, 19)) (M.Shape (19, 26)))) (extract p original)
        )
    ,
        ( "embedding / empty message is an exact no-op even with no full carriers"
        , do
            let original = picture 3 19
            (out, p) <- either (fail . show) pure (embed [] original)
            expect (fmap M.toList (I.channels original)) (fmap M.toList (I.channels out))
            expect (Right []) (extract p out)
        )
    ]

type Writer = [Bit] -> Picture -> Either EmbeddingError (Picture, Plan)

checkMessage :: Writer -> BlockSize -> [Bit] -> Picture -> IO ()
checkMessage write size@(BlockSize bh bw) bits original = do
    (marked, p) <- either (fail . show) pure (write bits original)
    expect size (carrierSize (planConfig p))
    expect (length bits) (bitCount p)
    out <- png marked
    let h = I.height original
        w = I.width original
        cols = w `div` bw
        used (i, j) =
            let (r, c) = (i `div` bh, j `div` bw)
             in r < h `div` bh && c < cols && r * cols + c < length bits
    expect (h, w) (I.height out, I.width out)
    expect (M.toList (alpha (I.channels original))) (M.toList (alpha (I.channels out)))
    forM_ [(i, j) | i <- [0 .. h - 1], j <- [0 .. w - 1], not (used (i, j))] $ \pos ->
        expect (I.pixelAt original pos) (I.pixelAt out pos)
    expect (Right bits) (extract p out)

tests :: [Test]
tests =
    [
        ( "PNG / recover either bit from one full RGBA8 block"
        , forM_ [[Zero], [One]] $ \bits -> checkMessage embed (BlockSize 8 8) bits (picture 8 8)
        )
    ,
        ( "PNG / manual six bits, right and bottom edges unchanged"
        , do
            s <- step 0.04
            let size = BlockSize 8 8
            checkMessage (embedWith size s) size [Zero, One, One, Zero, Zero, One] (picture 19 26)
        )
    ,
        ( "PNG / automatic settings with complementary payload"
        , checkMessage embed (BlockSize 8 8) [One, Zero, Zero, One, One, Zero] (picture 19 26)
        )
    ,
        ( "PNG / 16x16 and 4x4, unused complete blocks unchanged"
        , do
            checkMessage embed (BlockSize 16 16) [One] (picture 19 35)
            checkMessage embed (BlockSize 4 4) [One, One, Zero, One, Zero, Zero, One] (picture 19 26)
        )
    ,
        ( "PNG / manual rectangular blocks and unoccupied carriers"
        , do
            s <- step 0.05
            let size = BlockSize 6 10
            checkMessage (embedWith size s) size [Zero, One, One] (picture 19 26)
        )
    ]
