{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE InstanceSigs #-}
{-# LANGUAGE KindSignatures #-}
{-# LANGUAGE MultiParamTypeClasses #-}

-- | Planar images with one shared logical shape. Coordinates use (row, column).
module Data.Image (
    Image,
    ImageOf,
    Plane (..),
    fromChannels,
    fromRGB,
    channels,
    height,
    width,
    pixelAt,
    mapImage,
) where

import Data.Color (RGB (..))
import Data.Foldable (toList)
import Data.Kind (Type)
import qualified Data.Matrix as M
import Data.Vector.Unboxed (Unbox)

{- | A plane reports (height, width) and returns Nothing outside its bounds.
The storage backend determines which sample types it supports.
-}
class Plane (plane :: Type -> Type) a where
    planeShape :: plane a -> (Int, Int)
    sampleAt :: plane a -> (Int, Int) -> Maybe a

instance (Unbox a) => Plane M.Matrix a where
    planeShape :: (Unbox a) => M.Matrix a -> (Int, Int)
    planeShape = M.shape
    sampleAt :: (Unbox a) => M.Matrix a -> (Int, Int) -> Maybe a
    sampleAt = M.at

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

-- | Collect one sample from each plane without flattening its matrix view.
pixelAt :: (Traversable color, Plane plane a) => ImageOf plane color a -> (Int, Int) -> Maybe (color a)
pixelAt img pos = traverse (`sampleAt` pos) (channels img)

{- | Apply a scalar function to every channel, including alpha if present.
This changes sample values or precision, not the color model.
-}
mapImage :: (Functor color, Unbox a, Unbox b) => (a -> b) -> Image color a -> Image color b
mapImage f (ImageOf h w planes) = ImageOf h w (fmap (M.mapMatrix f) planes)
