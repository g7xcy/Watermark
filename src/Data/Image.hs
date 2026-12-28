{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE InstanceSigs #-}
{-# LANGUAGE KindSignatures #-}
{-# LANGUAGE MultiParamTypeClasses #-}

{- | Planar images with one shared logical shape. Coordinates use @(row, column)@.

Use @ImageOf plane color a@ for operations that can read any 'Plane'.
Use 'ImageOfMatrix' when the operation needs matrix views, for example
to crop every channel without copying samples.
-}
module Data.Image (
    ImageOf,
    ImageOfMatrix,
    Image8 (..),
    Plane (..),
    generateImage,
    fromChannels,
    fromRGB,
    subImage,
    unsafeSubImage,
    channels,
    height,
    width,
    pixelAt,
    unsafePixelAt,
    mapImage,
    mapPixel,
) where

import Data.BlockView (PixelPos)
import Data.Color (ColorModel, RGB (..), RGBA, YCbCr, splitChannels)
import Data.Foldable (toList)
import Data.Kind (Type)
import Data.Vector.Unboxed (Unbox)
import Data.Word (Word8)

import qualified Data.Matrix as M

{- | A plane reports (height, width) and returns Nothing outside its bounds.
The storage backend determines which sample types it supports.
-}
class Plane (plane :: Type -> Type) a where
    -- | Logical @(height, width)@ of the plane.
    planeShape :: plane a -> (Int, Int)

    -- | Read a zero-based @(row, column)@, returning 'Nothing' outside the plane.
    sampleAt :: plane a -> (Int, Int) -> Maybe a

    {- | Read a position known to be inside 'planeShape'. At every such position,
    instances must satisfy @sampleAt p pos == Just (unsafeSampleAt p pos)@.
    Behaviour outside the plane is unspecified.
    -}
    unsafeSampleAt :: plane a -> (Int, Int) -> a

instance (Unbox a) => Plane M.Matrix a where
    planeShape :: (Unbox a) => M.Matrix a -> (Int, Int)
    planeShape m = let M.Shape dims = M.shape m in dims
    sampleAt :: (Unbox a) => M.Matrix a -> (Int, Int) -> Maybe a
    sampleAt m = M.at m . M.PixelPos
    unsafeSampleAt :: (Unbox a) => M.Matrix a -> (Int, Int) -> a
    unsafeSampleAt m = M.unsafeAt m . M.PixelPos

{- | A @color@ layout containing one @plane a@ per channel. The layout must
be nonempty. Every plane must have the same logical height and width,
even if one dimension is zero. Subsampled chroma is excluded.

Use 'fromChannels' to check these conditions. Treat the record fields
as read-only so that the stored dimensions stay consistent with the planes.
-}
data ImageOf (plane :: Type -> Type) (color :: Type -> Type) a = ImageOf
    { height :: !Int
    -- ^ Number of visible rows. A zero height still preserves the width.
    , width :: !Int
    -- ^ Number of visible columns, independent of the backing row stride.
    , channels :: !(color (plane a))
    -- ^ All planes in their original layout, including alpha when present.
    }

{- | An t'ImageOf' with one matrix per channel. For example, the channels
of @ImageOfMatrix RGB Word8@ have type @RGB (M.Matrix Word8)@.
-}
type ImageOfMatrix = ImageOf M.Matrix

{- | An 8-bit color image whose layout is known at run time. Matching a
constructor recovers the corresponding statically typed planes. YCbCr
samples are bytes, with neutral chroma encoded as 128.
-}
data Image8
    = RGB8 (ImageOfMatrix RGB Word8)
    | RGBA8 (ImageOfMatrix RGBA Word8)
    | YCbCr8 (ImageOfMatrix YCbCr Word8)

{- | Build an image of the given height and width from one sampler per channel.
Each sampler receives zero-based @(row, column)@ coordinates. For example,
@generateImage 2 3 (RGB fst snd (const 255))@ gives @RGB 1 2 255@ at @(1, 2)@.

Supply at least one channel. The 'Functor' constraint cannot enforce this.
Both dimensions must be nonnegative and their product must fit in an 'Int'.
A zero dimension preserves the other dimension and no sampler is evaluated.
-}
generateImage
    :: (Functor color, Unbox a)
    => Int
    -- ^ Height in rows.
    -> Int
    -- ^ Width in columns.
    -> color ((Int, Int) -> a)
    -- ^ One sampler per channel, each taking the same local coordinates.
    -> ImageOfMatrix color a
    -- ^ An image with one newly generated matrix per channel.
generateImage h w fs = ImageOf h w (fmap generatePlane fs)
    where
        generatePlane f = M.generate h w (\(M.PixelPos pos) -> f pos)

{- | Assemble existing planes without copying their samples. Return 'Nothing'
for an empty collection, a negative dimension or a shape mismatch.
Equal areas alone are insufficient. A 2×3 plane and a 3×2 plane cannot
share a pixel coordinate system. Matching 0×3 planes are valid.
-}
fromChannels
    :: (Foldable (color :: Type -> Type), Plane (plane :: Type -> Type) a)
    => color (plane a) -> Maybe (ImageOf plane color a)
fromChannels planes =
    case toList planes of
        [] -> Nothing
        p : rest
            | h >= 0 && w >= 0 && all ((== dims) . planeShape) rest ->
                Just (ImageOf h w planes)
            | otherwise -> Nothing
            where
                dims@(h, w) = planeShape p

{- | Combine red, green and blue matrix views using 'fromChannels'.
Each matrix may have its own offset and stride.
-}
fromRGB
    :: (Unbox a)
    => M.Matrix a
    -- ^ Red plane.
    -> M.Matrix a
    -- ^ Green plane.
    -> M.Matrix a
    -- ^ Blue plane.
    -> Maybe (ImageOfMatrix RGB a)
    -- ^ An RGB image, or 'Nothing' if the logical shapes differ.
fromRGB r g b = fromChannels (RGB r g b)

-- | Apply one validated rectangle to every plane in its own coordinate system.
unsafeCropChannels
    :: (Functor color) => PixelPos -> M.Shape -> color (M.Matrix a) -> color (M.Matrix a)
unsafeCropChannels origin size = fmap (M.unsafeSubMatrix origin size)

-- | Check the rectangle on each plane. A single failed crop rejects the entire layout.
cropChannels
    :: (Traversable color) => PixelPos -> M.Shape -> color (M.Matrix a) -> Maybe (color (M.Matrix a))
cropChannels origin size = traverse (M.subMatrix origin size)

{- | Crop all channels, including alpha, without copying samples.
The rectangle must fit inside the current image. A nested crop cannot
reach pixels hidden by its parent.

For a 5×7 image, the following crop has 2 rows and 3 columns. Its local
pixel @(1, 2)@ corresponds to source pixel @(4, 6)@.

> subImage (M.PixelPos (3, 4)) (M.Shape (2, 3)) img
-}
subImage
    :: (Traversable color)
    => PixelPos
    -- ^ Zero-based top-left pixel in the current image.
    -> M.Shape
    -- ^ Requested (height, width). Both must be positive.
    -> ImageOfMatrix color a
    -- ^ Source image with equally sized planes.
    -> Maybe (ImageOfMatrix color a)
    -- ^ A view of the requested size, or 'Nothing' for an invalid rectangle.
subImage origin size@(M.Shape (h, w)) (ImageOf _ _ _channels) = do
    cropped <- cropChannels origin size _channels
    pure (ImageOf h w cropped)

{- | Crop a rectangle already known to fit every channel. For an origin
@(i, j)@ and extent @(h, w)@ the caller must ensure

> 0 <= i && 0 < h && h <= height img - i
> 0 <= j && 0 < w && w <= width img - j

The result shares each plane's storage. An invalid rectangle can expose
hidden samples or fail on a later read. Use 'subImage' for unchecked input.
-}
unsafeSubImage
    :: (Functor color)
    => PixelPos
    -- ^ Zero-based top-left pixel relative to the current image.
    -> M.Shape
    -- ^ Validated (height, width), including any clipping at block edges.
    -> ImageOfMatrix color a
    -- ^ Source image.
    -> ImageOfMatrix color a
    -- ^ A view whose dimensions and plane shapes equal the supplied extent.
unsafeSubImage origin size@(M.Shape (h, w)) (ImageOf _ _ _channels) = ImageOf h w (unsafeCropChannels origin size _channels)

{- | Read all channels at a zero-based @(row, column)@ using 'unsafeSampleAt'.
The caller must ensure @0 <= row < height img@ and @0 <= column < width img@.
There are no valid positions if either dimension is zero.

For valid positions, @pixelAt img pos == Just (unsafePixelAt img pos)@.
Use 'pixelAt' if the position may be outside the image.
-}
unsafePixelAt :: (Functor color, Plane plane a) => ImageOf plane color a -> (Int, Int) -> color a
unsafePixelAt img pos = fmap (`unsafeSampleAt` pos) (channels img)

{- | Read a zero-based @(row, column)@ across all channels. Return 'Nothing'
if any plane lacks that position, including when either image axis is empty.
-}
pixelAt
    :: (Plane plane a, Traversable color) => ImageOf plane color a -> (Int, Int) -> Maybe (color a)
pixelAt img pos = traverse (`sampleAt` pos) (channels img)

{- | Apply a scalar function to every channel, including alpha if present.
This changes sample values or precision, not the color model.
-}
mapImage
    :: (Functor color, Unbox a, Unbox b) => (a -> b) -> ImageOfMatrix color a -> ImageOfMatrix color b
mapImage f (ImageOf h w planes) = ImageOf h w (fmap (M.mapMatrix f) planes)

{- | Transform whole pixels while preserving the logical height and width.
Unlike 'mapImage', the mapping function can combine input channels and
change both the colour model and the sample type.

Only the output needs a 'ColorModel' instance. 'splitChannels' turns the
transformed pixel sampler into a separate sampler for each output plane.
This can evaluate the mapping function more than once per pixel.

For every valid position @pos@:

> unsafePixelAt (mapPixel f img) pos == f (unsafePixelAt img pos)

For example, @mapPixel (\(RGB r g b) -> RGB b g r) img@ swaps red and blue.
An empty image keeps both dimensions without evaluating the mapping function.
-}
mapPixel
    :: (ColorModel colorB, Functor colorA, Plane plane a, Unbox b)
    => (colorA a -> colorB b) -> ImageOf plane colorA a -> ImageOfMatrix colorB b
mapPixel f img =
    let
        pixel = f . unsafePixelAt img
        samplers = splitChannels pixel
     in
        generateImage (height img) (width img) samplers
