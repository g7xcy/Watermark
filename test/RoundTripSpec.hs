module RoundTripSpec (tests) where

import Control.Monad (unless)
import Data.BlockView (BlockSize (..), reassemble, splitBlocks)
import Data.Color (RGB (..), WithAlpha (..), YCbCr (..))
import qualified Data.Image as I
import qualified Data.Matrix as M
import Data.Word (Word8)
import Image.ColorSpace (rgbToYCbCr, yCbCrToRGB)
import Image.Quantization (normalize8, quantize8)
import Signal.Transform.DCT2D (dct2, idct2)

-- Synthetic, spatially varying samples include hidden RGB at alpha zero.
-- Keep chroma signed and alpha byte-exact through the entire experiment.
tests :: [(String, IO ())]
tests = [test 16 24, test 9 13]
  where
    test h w =
        ( "round trip / RGBA with 8x8 luma blocks on " ++ show (h, w)
        , do
            let sample (i, j) = fromIntegral (31 * i + 7 * j) :: Word8
                img = I.generateImage h w (WithAlpha (RGB sample (sample . swap) (const 199)) sample)
                swap (i, j) = (j, i)
                WithAlpha rgb alphaPlane = I.channels img
            color <- maybe (fail "invalid RGB input") pure (I.fromChannels rgb)
            let YCbCr y cb cr = I.channels (I.mapPixel (rgbToYCbCr . fmap normalize8) color)
            blocks <- either (fail . show) pure (splitBlocks (BlockSize 8 8) y)
            yOut <- either (fail . show) pure (reassemble (fmap (idct2 . dct2) blocks))
            ycc <- maybe (fail "invalid output dimensions") pure (I.fromChannels (YCbCr yOut cb cr))
            let out = I.channels (I.mapPixel (fmap quantize8 . yCbCrToRGB) ycc)
            restored <- maybe (fail "alpha shape mismatch") pure (I.fromChannels (WithAlpha out alphaPlane))
            unless (fmap M.toList (I.channels img) == fmap M.toList (I.channels restored)) $
                fail "the unmodified transform pipeline changed a byte"
        )
