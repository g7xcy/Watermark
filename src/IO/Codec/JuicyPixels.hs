-- | Pure, lossless conversions between interleaved and planar RGB8 images.
module IO.Codec.JuicyPixels (
    decodeRGB8,
    fromRGB8,
    toRGB8,
) where

import qualified Codec.Picture as JP
import Data.Color (RGB (RGB))
import Data.Image (ImageOfMatrix, generateImage, height, unsafePixelAt, width)
import Data.Word (Word8)

-- | Extract the red byte from an interleaved RGB8 pixel.
getRed :: JP.PixelRGB8 -> Word8
getRed (JP.PixelRGB8 r _ _) = r

-- | Extract the green byte from an interleaved RGB8 pixel.
getGreen :: JP.PixelRGB8 -> Word8
getGreen (JP.PixelRGB8 _ g _) = g

-- | Extract the blue byte from an interleaved RGB8 pixel.
getBlue :: JP.PixelRGB8 -> Word8
getBlue (JP.PixelRGB8 _ _ b) = b

{- | Accept only a decoded 'JP.ImageRGB8' and split its pixels into planes
with 'fromRGB8'. All other pixel formats return 'Left', so this step never
discards alpha, changes the colour model or reduces the sample depth.
-}
decodeRGB8 :: JP.DynamicImage -> Either String (ImageOfMatrix RGB Word8)
decodeRGB8 (JP.ImageRGB8 img) = Right (fromRGB8 img)
decodeRGB8 _ = Left "Expected an RGB8 image"

{- | Convert a well-formed JuicyPixels image. Pixel (x, y) becomes (row y, column x).
Preserve all three channels and both dimensions, including zero extents.
-}
fromRGB8 :: JP.Image JP.PixelRGB8 -> ImageOfMatrix RGB Word8
fromRGB8 img@(JP.Image _width _height _) =
    let at = uncurry $ flip $ JP.pixelAt img
     in generateImage _height _width $ fmap (. at) (RGB getRed getGreen getBlue)

{- | Export the logical pixels of each plane, including cropped and transposed views.
JuicyPixels requests only in-bounds @(x, y)@ positions. Swapping them to
@(row, column)@ gives valid coordinates for 'unsafePixelAt' on every plane.
The result has the same width and height as the input.
-}
toRGB8 :: ImageOfMatrix RGB Word8 -> JP.Image JP.PixelRGB8
toRGB8 img =
    let
        rgbToRgb8 :: RGB Word8 -> JP.PixelRGB8
        rgbToRgb8 (RGB r g b) = JP.PixelRGB8 r g b
        f x y = rgbToRgb8 $ unsafePixelAt img (y, x)
     in
        JP.generateImage f (width img) (height img)
