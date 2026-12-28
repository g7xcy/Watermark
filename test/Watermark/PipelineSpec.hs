module Watermark.PipelineSpec (regression, endToEnd, distortion) where

import qualified Codec.Picture as JP
import qualified Data.ByteString.Lazy as BL
import qualified Data.Matrix as M
import IO.Codec.JuicyPixels (fromRGBA8)
import Control.Monad (forM_)
import Data.Color (RGB (..), WithAlpha (..))
import qualified Data.Image as I
import Data.Matrix (Shape (..))
import Data.Word (Word8)
import IO.IO (readRGBA8, writePngRGBA8)
import ImageIOSpec (withImageFile)
import Watermark.Embedding
import Watermark.Plan (PlanError (..), capacity)
import Watermark.QIM (Bit (..))
import Watermark.Support (Test, expect)

-- The public README example. The last complete row borders a partial column.
grey :: Int -> Int -> Picture
grey h w = I.generateImage h w (WithAlpha (RGB g g g) (const 255))
  where
    g = const 128

payload :: [Bit]
payload = [Zero, One, One, Zero, Zero, One]

regression :: [Test]
regression =
    [ ("regression / README capacity and exact bits", do
        (marked, p) <- either (fail . show) pure (embed payload (grey 19 26))
        expect 6 (capacity p)
        expect (Right payload) (extract p marked))
    , ("regression / fail explicitly beyond the smallest block capacity", do
        case embed [One, Zero] (grey 4 4) of
            Left err -> expect (PlanningFailed (InsufficientCapacity 2 1)) err
            Right _ -> fail "silently accepted two bits in one carrier")
    ]

endToEnd :: [Test]
endToEnd =
    [ ("file E2E / source PNG to marked PNG, preserve original", do
        withImageFile "source.png" $ \src ->
            withImageFile "marked.png" $ \dst -> do
                let readPng path = readRGBA8 path >>= either fail pure
                writePngRGBA8 src (grey 19 26)
                original <- readPng src
                (marked, p) <- either (fail . show) pure (embed payload original)
                writePngRGBA8 dst marked
                output <- readPng dst
                expect (Right payload) (extract p output)
                unchanged <- readPng src
                forM_ [(i,j) | i <- [0..18], j <- [0..25]] $ \pos -> do
                    expect (I.pixelAt original pos) (I.pixelAt unchanged pos)
                    expect (I.pixelAt marked pos) (I.pixelAt output pos))
    ]

changeRGB :: (Word8 -> Word8) -> Picture -> Picture
changeRGB f = I.mapPixel $ \(WithAlpha rgb a) -> WithAlpha (fmap f rgb) a

distortion :: [Test]
distortion =
    [ ("distortion / constant brightness without clipping, BER = 0", do
        (marked, p) <- either (fail . show) pure (embed payload (grey 19 26))
        forM_ [-16, 16] $ \delta -> do
            let shift x = fromIntegral (fromIntegral x + (delta :: Int))
            expect (Right payload) (extract p (changeRGB shift marked)))
    , ("distortion / crop must return the two shapes in order", do
        (marked, p) <- either (fail . show) pure (embed payload (grey 19 26))
        let crop = I.subImage (M.PixelPos (0,0)) (Shape (18,26)) marked
        cropped <- maybe (fail "crop failed") pure crop
        expect (Left (ShapeMismatch (Shape (19,26)) (Shape (18,26)))) (extract p cropped))
    , ("distortion / JPEG quality sweep, report bit errors", do
        let bits = take 64 (cycle payload)
        (marked, p) <- either (fail . show) pure (embed bits (grey 64 64))
        expect (Right bits) (extract p marked)
        let pixel x y = case I.unsafePixelAt marked (y,x) of
                WithAlpha (RGB r _ _) _ -> JP.PixelYCbCr8 r 128 128
            ycc = JP.generateImage pixel 64 64
        forM_ [95, 85, 70] $ \quality -> do
            let bytes = BL.toStrict (JP.encodeJpegAtQuality quality ycc)
            jpg <- either fail pure (JP.decodeJpeg bytes)
            let decoded = fromRGBA8 (JP.convertRGBA8 jpg)
            got <- either (fail . show) pure (extract p decoded)
            expect (length bits) (length got)
            let errors = length (filter id (zipWith (/=) bits got))
            putStrLn ("JPEG quality=" ++ show quality ++ " BER=" ++ show errors ++ "/" ++ show (length bits)))
    ]
