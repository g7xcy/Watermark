module Data.Matrix (
    Matrix,
    Shape (..),
    PixelPos (..),
    rows,
    cols,
    shape,
    fromVector,
    fromList,
    toList,
    generate,
    at,
    unsafeAt,
    mapMatrix,
    transpose,
    subMatrix,
    unsafeSubMatrix,
) where

import Data.Tuple (swap)
import qualified Data.Vector.Unboxed as V

-- | Logical (height, width) of a matrix or a block, in elements.
newtype Shape = Shape (Int, Int)
    deriving (Eq, Show)

-- | Zero-based (row, column) in the current logical matrix view.
newtype PixelPos = PixelPos (Int, Int)
    deriving (Eq, Show)

{- | Logical coordinates and their mapping into the backing vector.
Keep this private so only compatible views and vectors can be paired.
-}
data MatrixView = MatrixView
    { viewRows :: !Int
    , viewCols :: !Int
    , index :: (Int, Int) -> Int
    }

data Matrix a = Matrix
    { view :: !MatrixView
    , elements :: !(V.Vector a)
    }

rowMajorView :: Int -> Int -> MatrixView
rowMajorView r c = MatrixView r c (\(i, j) -> i * c + j)

transposeView :: MatrixView -> MatrixView
transposeView (MatrixView r c ix) = MatrixView c r (ix . swap)

{- | Translate local coordinates into the parent view before applying its
index mapping. The caller must have validated the crop rectangle.
-}
unsafeCropView :: PixelPos -> Shape -> MatrixView -> MatrixView
unsafeCropView (PixelPos (i, j)) (Shape (h, w)) (MatrixView _ _ ix) =
    let offset (x, y) = (i + x, j + y)
     in MatrixView h w (ix . offset)

cropView :: PixelPos -> Shape -> MatrixView -> Maybe MatrixView
cropView origin@(PixelPos (i, j)) size@(Shape (h, w)) v@(MatrixView r c _)
    | i < 0 || j < 0 = Nothing
    | h <= 0 || w <= 0 = Nothing
    -- Compare against the remaining extent to avoid overflowing i+h or j+w.
    | h > r - i || w > c - j = Nothing
    | otherwise = Just (unsafeCropView origin size v)

rows, cols :: Matrix a -> Int
rows = viewRows . view
cols = viewCols . view

shape :: Matrix a -> Shape
shape m = Shape (rows m, cols m)

fromVector :: (V.Unbox a) => Int -> Int -> V.Vector a -> Maybe (Matrix a)
fromVector r c v
    | r < 0 || c < 0 = Nothing
    | toInteger (V.length v) /= toInteger r * toInteger c = Nothing
    | otherwise = Just (Matrix (rowMajorView r c) v)

fromList :: (V.Unbox a) => Int -> Int -> [a] -> Maybe (Matrix a)
fromList r c xs
    | r < 0 || c < 0 = Nothing
    | toInteger (length xs) /= toInteger r * toInteger c = Nothing
    | otherwise = Just (Matrix (rowMajorView r c) (V.fromList xs))

-- | Visit only visible elements, in logical row-major order.
toList :: (V.Unbox a) => Matrix a -> [a]
toList (Matrix (MatrixView r c ix) xs) =
    [xs V.! ix (i, j) | i <- [0 .. r - 1], j <- [0 .. c - 1]]

-- | Dimensions must be nonnegative and the element count must fit in Int.
generate :: (V.Unbox a) => Int -> Int -> (PixelPos -> a) -> Matrix a
generate r c f
    | r < 0 || c < 0 = error "Data.Matrix.generate: negative dimension"
    | toInteger r * toInteger c > toInteger (maxBound :: Int) =
        error "Data.Matrix.generate: element count exceeds Int"
    | otherwise = Matrix (rowMajorView r c) (V.generate (r * c) (f . PixelPos . (`divMod` c)))

-- | Read a zero-based @(row, column)@, returning 'Nothing' outside the current view.
at :: (V.Unbox a) => Matrix a -> PixelPos -> Maybe a
at m (PixelPos p@(i, j))
    | i < 0 || j < 0 = Nothing
    | i >= rows m || j >= cols m = Nothing
    | otherwise = elements m V.!? index (view m) p

{- | Read a zero-based @(row, column)@ through the current view without checking
its logical bounds. The caller must ensure @0 <= row < rows m@ and
@0 <= column < cols m@, including after a crop or transpose.

The backing vector checks only the resulting linear index. An invalid position
can read a different row or a hidden element, or raise an exception.
Use 'at' when the coordinates have not been validated.
-}
unsafeAt :: (V.Unbox a) => Matrix a -> PixelPos -> a
unsafeAt m (PixelPos p) = (V.!) (elements m) (index (view m) p)

{- | Full views (including transposes) cover the vector exactly once.
For a crop, allocate a compact result and never evaluate hidden pixels.
-}
mapMatrix :: (V.Unbox a, V.Unbox b) => (a -> b) -> Matrix a -> Matrix b
mapMatrix f (Matrix v@(MatrixView r c ix) xs)
    | r * c == V.length xs = Matrix v (V.map f xs)
    | otherwise = generate r c (\(PixelPos p) -> f (xs V.! ix p))

-- | Both geometric operations share the original vector.
transpose :: Matrix a -> Matrix a
transpose (Matrix v xs) = Matrix (transposeView v) xs

-- | Crop by zero-based origin and positive (height, width).
subMatrix :: PixelPos -> Shape -> Matrix a -> Maybe (Matrix a)
subMatrix origin size (Matrix v xs) = do
    cropped <- cropView origin size v
    pure (Matrix cropped xs)

{- | Share the backing vector and crop the current logical view without checks.
For @unsafeSubMatrix (PixelPos (i, j)) (Shape (h, w)) m@ the caller must guarantee:

> 0 <= i && 0 < h && h <= rows m - i
> 0 <= j && 0 < w && w <= cols m - j

An invalid view can expose pixels outside its parent or fail on a later
read. Use 'subMatrix' when the rectangle has not been validated.
-}
unsafeSubMatrix :: PixelPos -> Shape -> Matrix a -> Matrix a
unsafeSubMatrix origin size (Matrix v xs) = Matrix (unsafeCropView origin size v) xs
