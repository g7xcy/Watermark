{-# LANGUAGE DeriveTraversable #-}
{-# LANGUAGE InstanceSigs #-}
{-# LANGUAGE KindSignatures #-}

{- | Channel layouts. A field can hold a sample, a plane, or any other value.
These types do not prescribe a numeric range, transfer function or color profile.
-}
module Data.Color (
    ColorModel,
    Gray (..),
    RGB (..),
    YCbCr (..),
    WithAlpha (..),
    RGBA,
    splitChannels,
) where

import Data.Kind (Type)

{- | A fixed, nonempty channel layout with one projection per channel.
'Functor' lets us transform the contents of an existing layout. 'ColorModel'
also supplies a layout filled with functions that select individual samples
from a whole pixel.

For example, the RGB instance stores @RGB red green blue@. Its type is
@RGB (RGB a -> a)@. The first field holds 'red', which takes a whole
@RGB a@ pixel and returns its red sample. The other fields work analogously.

Each projection must select the field it occupies. Applying all projections
to the same pixel must reconstruct it, for every sample type:

> fmap ($ pixel) channelSelectors == pixel

The equality expresses a law, with no 'Eq' constraint on the samples.
Clients can obtain the selectors through @splitChannels id@.
-}
class (Functor color) => ColorModel color where
    -- | The channel layout itself, with each sample replaced by its projection.
    channelSelectors :: color (color a -> a)

instance ColorModel RGB where
    channelSelectors :: RGB (RGB a -> a)
    channelSelectors = RGB red green blue

instance ColorModel Gray where
    channelSelectors :: Gray (Gray a -> a)
    channelSelectors = Gray{gray = gray}

instance ColorModel YCbCr where
    channelSelectors :: YCbCr (YCbCr a -> a)
    channelSelectors = YCbCr luma chromaBlue chromaRed

{- | Turn a pixel sampler into one sampler per output channel. Each
projection is composed with the same function, so the sampling position
@p@ can be a coordinate, an index, or any other input type.

For @f :: p -> RGB a@ the result is @RGB (red . f) (green . f) (blue . f)@.
Sampling every channel at the same position recovers the original pixel:

> fmap ($ pos) (splitChannels f) == f pos

For example, 'sequenceA' runs all three functions on the same input:

>>> let samplers = splitChannels (\x -> RGB x (x + 10) (x + 20))
>>> sequenceA samplers (3 :: Int)
RGB {red = 3, green = 13, blue = 23}

The same projection works on whole planes. For an RGB image backed by
matrices, @channels@ from "Data.Image" has the following specialized type:

> channels :: ImageOfMatrix RGB a -> RGB (Matrix a)

The RGB instance supplies one selector per field:

> channelSelectors = RGB red green blue

Substituting these selectors into 'splitChannels' gives:

> splitChannels channels
>   = fmap (. channels) (RGB red green blue)
>   = RGB (red   . channels)
>         (green . channels)
>         (blue  . channels)

Each field now holds a function that takes a whole image and returns
one channel matrix. No image is needed to build these functions.

> splitChannels channels :: RGB (ImageOfMatrix RGB a -> Matrix a)
-}
splitChannels :: (ColorModel color) => (p -> color a) -> color (p -> a)
splitChannels f = fmap (. f) channelSelectors

-- | A single grayscale channel. Its sample type determines the representation.
newtype Gray (a :: Type) = Gray
    { gray :: a
    -- ^ Intensity sample or plane.
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

-- | Red, green and blue channels. Traversal visits them in that order.
data RGB (a :: Type) = RGB
    { red :: a
    -- ^ Red sample or plane.
    , green :: a
    -- ^ Green sample or plane.
    , blue :: a
    -- ^ Blue sample or plane.
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

-- | Luma followed by the blue-difference and red-difference channels.
data YCbCr (a :: Type) = YCbCr
    { luma :: a
    -- ^ Luma (Y').
    , chromaBlue :: a
    -- ^ Blue-difference chroma (Cb).
    , chromaRed :: a
    -- ^ Red-difference chroma (Cr).
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

-- | Keep alpha separate from the color model. Traversal visits it last.
data WithAlpha (color :: Type -> Type) (a :: Type) = WithAlpha
    { colorChannels :: color a
    -- ^ Underlying color layout, in its usual channel order.
    , alpha :: a
    -- ^ Opacity sample or plane. The layout does not prescribe premultiplication.
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

-- | RGB with an additional alpha channel. Traversal order is red, green, blue, alpha.
type RGBA = WithAlpha RGB
