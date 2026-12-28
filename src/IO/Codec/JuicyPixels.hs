{- | Convert between JuicyPixels images with interleaved samples and
images with one matrix per channel. All conversions here are pure.
File access belongs to "IO.IO".

== Choosing a conversion

* Use 'decodeImage8' to keep the decoded layout, or 'decodeRGB8' and
  'decodeRGBA8' to require a specific layout.
* Given a 'JP.Image' with a known pixel type, use 'fromRGB8' or
  'fromRGBA8' for RGB with or without alpha, or 'fromYCbCr8' for YCbCr.
* Given an 'ImageOfMatrix', use 'toRGB8' or 'toRGBA8' to pack its
  visible samples for JuicyPixels.

== From one pixel to a whole image

Each typed conversion defines a local function for one pixel. The
shared helpers handle dimensions, coordinates and channel traversal.
For example, the two directions for RGBA8 use these local mappings.

> fromPixelRGBA8 (JP.PixelRGBA8 r g b a) = WithAlpha (RGB r g b) a
> toPixelRGBA8 (WithAlpha (RGB r g b) a) = JP.PixelRGBA8 r g b a

The helpers exchange the coordinate conventions exactly once in each
direction. In a 3-column, 2-row image the top right pixel has JuicyPixels
coordinates @(x, y) = (2, 0)@ and matrix coordinates @(row, col) = (0, 2)@.
The matrix has 2 rows and 3 columns. The image keeps its orientation.

== Round-trip laws

For well-formed images of representable size, the RGB8 and RGBA8
conversions preserve every channel, including RGB at zero alpha.

> fromRGB8  . toRGB8    = id
> toRGB8    . fromRGB8  = id
> fromRGBA8 . toRGBA8   = id
> toRGBA8   . fromRGBA8 = id

Equality here means equal width, height and pixel values at every valid
coordinate. An empty axis still leaves the other dimension observable.
A cropped or transposed view can return as a contiguous image with the
same visible pixels but different offsets, strides and backing storage.

Each direction follows from the corresponding law on individual pixels.
Given @decode :: pixel -> color sample@ and @encode :: color sample -> pixel@,
the internal helpers lift these laws to images.

> decode . encode = id  implies  fromJuicyPixels decode . toJuicyPixels encode = id
> encode . decode = id  implies  toJuicyPixels encode . fromJuicyPixels decode = id

Both rely on the 'ColorModel' reconstruction law. For any sampler @f@,
reading all its planes at one position recovers the complete color there.

> fmap ($ pos) (splitChannels f) = f pos

The coordinate swaps cancel. Only the composition of the two pixel
conversions remains. A conversion that discards alpha cannot recover arbitrary
RGBA pixels on the return trip.
-}
module IO.Codec.JuicyPixels (
    -- * Detect the pixel layout
    decodeImage8,

    -- * RGB8
    decodeRGB8,
    fromRGB8,
    toRGB8,

    -- * RGBA8
    decodeRGBA8,
    fromRGBA8,
    toRGBA8,

    -- * YCbCr8
    fromYCbCr8,
) where

import Data.Color (ColorModel, RGB (RGB), RGBA, WithAlpha (WithAlpha), YCbCr (YCbCr), splitChannels)
import Data.Image (Image8 (..), ImageOfMatrix, generateImage, height, unsafePixelAt, width)
import Data.Vector.Unboxed (Unbox)
import Data.Word (Word8)

import qualified Codec.Picture as JP

{- | Preserve the decoded pixel format. Errors identify the unsupported
layout. No color conversion, alpha synthesis or bit-depth reduction is performed.
-}
decodeImage8 :: JP.DynamicImage -> Either String Image8
decodeImage8 image = case image of
    JP.ImageRGB8 img -> Right (RGB8 (fromRGB8 img))
    JP.ImageRGBA8 img -> Right (RGBA8 (fromRGBA8 img))
    JP.ImageYCbCr8 img -> Right (YCbCr8 (fromYCbCr8 img))
    JP.ImageY8 _ -> unsupported "Y8"
    JP.ImageY16 _ -> unsupported "Y16"
    JP.ImageY32 _ -> unsupported "Y32"
    JP.ImageYF _ -> unsupported "YF"
    JP.ImageYA8 _ -> unsupported "YA8"
    JP.ImageYA16 _ -> unsupported "YA16"
    JP.ImageRGB16 _ -> unsupported "RGB16"
    JP.ImageRGBF _ -> unsupported "RGBF"
    JP.ImageRGBA16 _ -> unsupported "RGBA16"
    JP.ImageCMYK8 _ -> unsupported "CMYK8"
    JP.ImageCMYK16 _ -> unsupported "CMYK16"
    where
        unsupported fmt = Left ("Unsupported pixel format " ++ fmt ++ ". Expected RGB8, RGBA8 or YCbCr8.")

{- | Decode each packed pixel into a complete color. 'splitChannels' uses
the projections supplied by 'ColorModel' to give 'generateImage' one
sampler per plane. The input to each sampler is a matrix position.

> f               :: (Int, Int) -> color sample
> splitChannels f :: color ((Int, Int) -> sample)

For RGBA8 the second type specializes to @RGBA ((Int, Int) -> Word8)@.
Each field now holds a function that reads just that channel from the
color at the requested position. Applying every field at the same
position recovers the decoded pixel by the 'ColorModel' law.

For every in-bounds position,

> unsafePixelAt (fromJuicyPixels decode img) (y, x) = decode (JP.pixelAt img x y)
-}
fromJuicyPixels
    :: (ColorModel color, JP.Pixel pixel, Unbox sample)
    => (pixel -> color sample) -> JP.Image pixel -> ImageOfMatrix color sample
fromJuicyPixels decode img@(JP.Image _width _height _) =
    let f (row, col) = decode (JP.pixelAt img col row)
     in generateImage _height _width (splitChannels f)

{- | Encode the visible color at each position as one packed pixel.
The planes already supply the channel layout, so 'Functor' suffices
to sample them all at the same logical position. The pixel encoder
receives the resulting @color sample@ as a whole.

'JP.generateImage' supplies coordinates within the requested width and
height. Since every plane shares these dimensions, @(y, x)@ is a valid
position for 'unsafePixelAt', even on a cropped or transposed view.
An empty axis leaves no positions to sample.

For every in-bounds position,

> JP.pixelAt (toJuicyPixels encode img) x y = encode (unsafePixelAt img (y, x))
-}
toJuicyPixels
    :: (Functor color, JP.Pixel pixel, Unbox sample)
    => (color sample -> pixel) -> ImageOfMatrix color sample -> JP.Image pixel
toJuicyPixels encode img =
    let f x y = encode $ unsafePixelAt img (y, x)
     in JP.generateImage f (width img) (height img)

{- | Accept only a decoded 'JP.ImageRGB8' and split its pixels into planes
with 'fromRGB8'. All other pixel formats return 'Left', so this step never
discards alpha, changes the colour model or reduces the sample depth.

> decodeRGB8 (JP.ImageRGB8 img) = Right (fromRGB8 img)
-}
decodeRGB8 :: JP.DynamicImage -> Either String (ImageOfMatrix RGB Word8)
decodeRGB8 (JP.ImageRGB8 img) = Right (fromRGB8 img)
decodeRGB8 _ = Left "Expected an RGB8 image"

{- | Convert a well-formed JuicyPixels image. Pixel (x, y) becomes (row y, column x).
Preserve all three channels and both dimensions, including zero extents.

> unsafePixelAt (fromRGB8 img) (row, col) = RGB r g b
>   where JP.PixelRGB8 r g b = JP.pixelAt img col row
-}
fromRGB8 :: JP.Image JP.PixelRGB8 -> ImageOfMatrix RGB Word8
fromRGB8 = fromJuicyPixels $ \(JP.PixelRGB8 r g b) -> RGB r g b

{- | Export the logical pixels of each plane, including cropped and transposed views.
JuicyPixels requests only in-bounds @(x, y)@ positions. Swapping them to
@(row, column)@ gives valid coordinates for 'unsafePixelAt' on every plane.
The result has the same width and height as the input.

> JP.pixelAt (toRGB8 img) x y = JP.PixelRGB8 r g b
>   where RGB r g b = unsafePixelAt img (y, x)
-}
toRGB8 :: ImageOfMatrix RGB Word8 -> JP.Image JP.PixelRGB8
toRGB8 = toJuicyPixels $ \(RGB r g b) -> JP.PixelRGB8 r g b

{- | Accept only 'JP.ImageRGBA8'. Return a nonempty error message for any
other constructor, including RGB8 and RGBA16. Preserve all four bytes,
even when the alpha sample is zero.

> decodeRGBA8 (JP.ImageRGBA8 img) = Right (fromRGBA8 img)
-}
decodeRGBA8 :: JP.DynamicImage -> Either String (ImageOfMatrix RGBA Word8)
decodeRGBA8 (JP.ImageRGBA8 img) = Right (fromRGBA8 img)
decodeRGBA8 _ = Left "Expected an RGBA8 image"

{- | Convert a packed RGBA8 image to four full-resolution planes.
JuicyPixels @(x,y)@ corresponds to planar @(row y, column x)@. Preserve
the shape of empty images and keep RGB independent of opacity.

> unsafePixelAt (fromRGBA8 img) (row, col) = WithAlpha (RGB r g b) a
>   where JP.PixelRGBA8 r g b a = JP.pixelAt img col row
-}
fromRGBA8 :: JP.Image JP.PixelRGBA8 -> ImageOfMatrix RGBA Word8
fromRGBA8 = fromJuicyPixels $ \(JP.PixelRGBA8 r g b a) -> WithAlpha (RGB r g b) a

{- | Pack the visible samples in red, green, blue, alpha order.
Respect each plane's logical offset and stride, including cropped and
transposed views. Preserve both dimensions when either one is zero.

> JP.pixelAt (toRGBA8 img) x y = JP.PixelRGBA8 r g b a
>   where WithAlpha (RGB r g b) a = unsafePixelAt img (y, x)
-}
toRGBA8 :: ImageOfMatrix RGBA Word8 -> JP.Image JP.PixelRGBA8
toRGBA8 = toJuicyPixels $ \(WithAlpha (RGB r g b) a) -> JP.PixelRGBA8 r g b a

-- | Split decoded Y, Cb and Cr bytes into planes without a round trip through RGB.
fromYCbCr8 :: JP.Image JP.PixelYCbCr8 -> ImageOfMatrix YCbCr Word8
fromYCbCr8 = fromJuicyPixels $ \(JP.PixelYCbCr8 y cb cr) -> YCbCr y cb cr
