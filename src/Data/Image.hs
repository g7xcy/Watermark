{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE InstanceSigs #-}
{-# LANGUAGE KindSignatures #-}
{-# LANGUAGE MultiParamTypeClasses #-}

-- | Planar images with one shared logical shape. Coordinates use (row, column).
module Data.Image (
    Image,
    ImageOf,
    Plane (..),
    generateImage,
    fromChannels,
    fromRGB,
    channels,
    height,
    width,
    pixelAt,
    unsafePixelAt,
    mapImage,
    mapPixel,
) where

import Data.Color (ColorModel, RGB (..), splitChannels)
import Data.Foldable (toList)
import Data.Kind (Type)
import qualified Data.Matrix as M
import Data.Vector.Unboxed (Unbox)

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

{- | The constructor is private. A set of channels must be nonempty and
equally sized, even if a dimension is zero. Subsampled chroma is excluded.
-}
data ImageOf (plane :: Type -> Type) (color :: Type -> Type) a = ImageOf
    { height :: !Int
    , width :: !Int
    , channels :: !(color (plane a))
    }

-- | The usual backend. For example, @Image RGB Word8@.
type Image = ImageOf M.Matrix

{- | Build an image of the given height and width from one sampler per channel.
Each sampler receives zero-based @(row, column)@ coordinates. For example,
@generateImage 2 3 (RGB fst snd (const 255))@ gives @RGB 1 2 255@ at @(1, 2)@.

Supply at least one channel. The 'Functor' constraint cannot enforce this.
Both dimensions must be nonnegative and their product must fit in an 'Int'.
A zero dimension preserves the other dimension and no sampler is evaluated.
-}
generateImage :: (Functor color, Unbox a) => Int -> Int -> color ((Int, Int) -> a) -> Image color a
generateImage h w fs = ImageOf h w (fmap generatePlane fs)
  where
    generatePlane f = M.generate h w (\(M.PixelPos pos) -> f pos)

fromChannels :: (Foldable (color :: Type -> Type), Plane (plane :: Type -> Type) a) => color (plane a) -> Maybe (ImageOf plane color a)
fromChannels planes =
    case toList planes of
        [] -> Nothing
        p : rest
            | h >= 0 && w >= 0 && all ((== dims) . planeShape) rest ->
                Just (ImageOf h w planes)
            | otherwise -> Nothing
          where
            dims@(h, w) = planeShape p

fromRGB :: (Unbox a) => M.Matrix a -> M.Matrix a -> M.Matrix a -> Maybe (Image RGB a)
fromRGB r g b = fromChannels (RGB r g b)

{- | Read all channels at a zero-based @(row, column)@ using 'unsafeSampleAt'.
The caller must ensure @0 <= row < height img@ and @0 <= column < width img@.
There are no valid positions if either dimension is zero.

For valid positions, @pixelAt img pos == Just (unsafePixelAt img pos)@.
Use 'pixelAt' if the position may be outside the image.
-}
unsafePixelAt :: (Functor color, Plane plane a) => ImageOf plane color a -> (Int, Int) -> color a
unsafePixelAt img pos = fmap (`unsafeSampleAt` pos) (channels img)

-- | Collect one sample from each plane without flattening its matrix view.
pixelAt :: (Traversable color, Plane plane a) => ImageOf plane color a -> (Int, Int) -> Maybe (color a)
pixelAt img pos = traverse (`sampleAt` pos) (channels img)

{- | Apply a scalar function to every channel, including alpha if present.
This changes sample values or precision, not the color model.
-}
mapImage :: (Functor color, Unbox a, Unbox b) => (a -> b) -> Image color a -> Image color b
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
mapPixel :: (Functor colorA, ColorModel colorB, Plane plane a, Unbox b) => (colorA a -> colorB b) -> ImageOf plane colorA a -> Image colorB b
mapPixel f img =
    let pixel = f . unsafePixelAt img
        samplers = splitChannels pixel
     in generateImage (height img) (width img) samplers
