{-# LANGUAGE DeriveTraversable #-}
{-# LANGUAGE KindSignatures #-}

{- | Channel layouts. A field can hold a sample, a plane, or any other value.
These types do not prescribe a numeric range, transfer function or color profile.
-}
module Data.Color (
    Gray (..),
    RGB (..),
    YCbCr (..),
    WithAlpha (..),
    RGBA,
) where

import Data.Kind (Type)

newtype Gray (a :: Type) = Gray {gray :: a}
    deriving (Eq, Show, Functor, Foldable, Traversable)

data RGB (a :: Type) = RGB
    { red :: a
    , green :: a
    , blue :: a
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

data YCbCr (a :: Type) = YCbCr
    { luma :: a
    , chromaBlue :: a
    , chromaRed :: a
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

-- | Keep alpha separate from the color model. Traversal visits it last.
data WithAlpha (color :: Type -> Type) (a :: Type) = WithAlpha
    { colorChannels :: color a
    , alpha :: a
    }
    deriving (Eq, Show, Functor, Foldable, Traversable)

type RGBA = WithAlpha RGB
