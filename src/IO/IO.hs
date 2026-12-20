-- | File I/O for RGB8 images. Pure layout conversions live in "IO.Codec.JuicyPixels".
module IO.IO (
    readRGB8,
    writePngRGB8,
) where

import qualified Codec.Picture as JP
import Data.Color (RGB)
import Data.Image (Image, ImageOf (height, width), height, width)
import Data.Word (Word8)
import IO.Codec.JuicyPixels (decodeRGB8, toRGB8)

{- | Read an image by file content and accept only RGB8 pixels.
File and decoding errors reported by JuicyPixels pass through as 'Left'.
'decodeRGB8' also returns 'Left' for unsupported pixel formats.

The result contains the image dimensions and samples. A read followed by
'writePngRGB8' does not preserve source metadata such as an ICC profile.
-}
readRGB8 :: FilePath -> IO (Either String (Image RGB Word8))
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
writePngRGB8 :: FilePath -> Image RGB Word8 -> IO ()
writePngRGB8 file img
    | height img == 0 || width img == 0 = ioError (userError "Cannot write an empty PNG image")
    | otherwise = JP.savePngImage file (JP.ImageRGB8 . toRGB8 $ img)
