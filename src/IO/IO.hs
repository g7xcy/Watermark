-- | Read 8-bit color images and write RGB8 or RGBA8 PNGs.
module IO.IO (
    Image8 (..),
    readImage8,
    readRGB8,
    writePngRGB8,
    readRGBA8,
    writePngRGBA8,
) where

import Data.Color (RGB, RGBA)
import Data.Image (Image8 (..), ImageOfMatrix, height, width)
import Data.Word (Word8)
import IO.Codec.JuicyPixels (decodeImage8, decodeRGB8, decodeRGBA8, toRGB8, toRGBA8)

import qualified Codec.Picture as JP

{- | Read once by content and keep the RGB8, RGBA8 or YCbCr8 layout
reported by the decoder. Unsupported layouts and read errors return
'Left'. Use 'readRGB8' or 'readRGBA8' to require one specific layout.
-}
readImage8 :: FilePath -> IO (Either String Image8)
readImage8 = fmap (>>= decodeImage8) . JP.readImage

{- | Read an image by file content and accept only RGB8 pixels.
File and decoding errors reported by JuicyPixels pass through as 'Left'.
'decodeRGB8' also returns 'Left' for unsupported pixel formats.

The result contains the image dimensions and samples. A read followed by
'writePngRGB8' does not preserve source metadata such as an ICC profile.
-}
readRGB8 :: FilePath -> IO (Either String (ImageOfMatrix RGB Word8))
-- 'fmap' lifts the operation into IO. The inner bind runs decodeRGB8
-- only on Right and propagates the original Left unchanged.
readRGB8 = fmap (>>= decodeRGB8) . JP.readImage

{- | Write the visible pixels of the image as a lossless RGB8 PNG.
Cropped and transposed channels use their logical coordinates.

A zero width or height raises an I/O error before the destination is opened,
leaving any existing file untouched. For a nonempty image the write goes
directly to the destination. It may overwrite an existing file, and an I/O
failure during writing can leave a partial file.
-}
writePngRGB8 :: FilePath -> ImageOfMatrix RGB Word8 -> IO ()
writePngRGB8 file img
    | height img == 0 || width img == 0 = ioError (userError "Cannot write an empty PNG image")
    | otherwise = JP.savePngImage file (JP.ImageRGB8 . toRGB8 $ img)

{- | Read an RGBA8 image by content. Missing files, malformed data and
unsupported pixel formats must produce 'Left' with a nonempty message.
Like 'decodeRGBA8', this preserves RGB even at zero alpha.
-}
readRGBA8 :: FilePath -> IO (Either String (ImageOfMatrix RGBA Word8))
readRGBA8 = fmap (>>= decodeRGBA8) . JP.readImage

{- | Write the logical image as an 8-bit RGBA PNG. Reject an empty axis
with an I/O error before touching the destination. A successful write
may replace an existing file. A write failure can leave a partial file.
Reading the PNG back with 'readRGBA8' recovers the dimensions and all
four channels, including RGB at zero alpha. Metadata is not preserved.
-}
writePngRGBA8 :: FilePath -> ImageOfMatrix RGBA Word8 -> IO ()
writePngRGBA8 file img
    | height img == 0 || width img == 0 = ioError (userError "Cannot write an empty PNG image")
    | otherwise = JP.savePngImage file (JP.ImageRGBA8 . toRGBA8 $ img)
