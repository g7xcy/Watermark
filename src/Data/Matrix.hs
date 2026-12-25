{- | Rectangular views over unboxed vectors. All coordinates are zero-based
and relative to the current view. Dimensions use @(height, width)@.

'transpose' and 'subMatrix' share the original vector. A small crop can
therefore keep the entire source allocation alive.
-}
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
    mapRows,
    mapCols,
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
    -- ^ Height of the visible rectangle.
    , viewCols :: !Int
    -- ^ Width of the visible rectangle.
    , index :: (Int, Int) -> Int
    -- ^ Translate an in-bounds local coordinate to a backing-vector index.
    }

{- | A logical rectangle of elements of type @a@. Use 'at' for checked
access and 'toList' to enumerate the visible elements in row-major order.
-}
data Matrix a = Matrix
    { view :: !MatrixView
    -- ^ Logical bounds and coordinate mapping.
    , elements :: !(V.Vector a)
    -- ^ Backing storage, which may contain elements outside the view.
    }

-- | Map each complete row to consecutive indices, starting at zero.
rowMajorView :: Int -> Int -> MatrixView
rowMajorView r c = MatrixView r c (\(i, j) -> i * c + j)

-- | Swap the two logical axes before applying the existing index mapping.
transposeView :: MatrixView -> MatrixView
transposeView (MatrixView r c ix) = MatrixView c r (ix . swap)

{- | Translate local coordinates into the parent view before applying its
index mapping. The caller must have validated the crop rectangle.
-}
unsafeCropView :: PixelPos -> Shape -> MatrixView -> MatrixView
unsafeCropView (PixelPos (i, j)) (Shape (h, w)) (MatrixView _ _ ix) =
    let offset (x, y) = (i + x, j + y)
     in MatrixView h w (ix . offset)

-- | Validate a nonempty rectangle against the current logical bounds before shifting its origin.
cropView :: PixelPos -> Shape -> MatrixView -> Maybe MatrixView
cropView origin@(PixelPos (i, j)) size@(Shape (h, w)) v@(MatrixView r c _)
    | i < 0 || j < 0 = Nothing
    | h <= 0 || w <= 0 = Nothing
    -- Compare against the remaining extent to avoid overflowing i+h or j+w.
    | h > r - i || w > c - j = Nothing
    | otherwise = Just (unsafeCropView origin size v)

-- | Logical row and column counts, respectively. Either count may be zero.
rows, cols :: Matrix a -> Int
rows = viewRows . view
cols = viewCols . view

-- | Return @Shape (rows m, cols m)@, preserving both dimensions of an empty view.
shape :: Matrix a -> Shape
shape m = Shape (rows m, cols m)

{- | Interpret an unboxed vector in row-major order and reuse its storage.
The element count is checked using 'Integer' so the product cannot wrap.
-}
fromVector ::
    (V.Unbox a) =>
    -- | Number of rows.
    Int ->
    -- | Number of columns.
    Int ->
    -- | Elements in row-major order.
    V.Vector a ->
    -- | A matrix, or 'Nothing' for a negative dimension or an incorrect length.
    Maybe (Matrix a)
fromVector r c v
    | r < 0 || c < 0 = Nothing
    | toInteger (V.length v) /= toInteger r * toInteger c = Nothing
    | otherwise = Just (Matrix (rowMajorView r c) v)

{- | Pack a finite list into a row-major matrix. Return 'Nothing' if either
dimension is negative or the list length differs from the requested area.
An empty list is valid whenever at least one dimension is zero.

>>> fmap toList (fromList 2 2 [1, 2, 3, 4 :: Int])
Just [1,2,3,4]
-}
fromList ::
    (V.Unbox a) =>
    -- | Number of rows.
    Int ->
    -- | Number of columns.
    Int ->
    -- | Finite list, with the first row first.
    [a] ->
    -- | A matrix with exactly the requested shape on success.
    Maybe (Matrix a)
fromList r c xs
    | r < 0 || c < 0 = Nothing
    | toInteger (length xs) /= toInteger r * toInteger c = Nothing
    | otherwise = Just (Matrix (rowMajorView r c) (V.fromList xs))

-- | Visit only visible elements, in logical row-major order.
toList :: (V.Unbox a) => Matrix a -> [a]
toList (Matrix (MatrixView r c ix) xs) =
    [xs V.! ix (i, j) | i <- [0 .. r - 1], j <- [0 .. c - 1]]

{- | Generate elements in row-major order. A negative dimension or an area
that exceeds 'Int' raises an error. Empty shapes never demand the sampler.
-}
generate ::
    (V.Unbox a) =>
    -- | Number of rows.
    Int ->
    -- | Number of columns.
    Int ->
    -- | Compute one element at a zero-based pixel position.
    (PixelPos -> a) ->
    -- | A matrix of the requested dimensions.
    Matrix a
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

{- | Swap rows and columns without moving elements. Position @(i, j)@
in the result reads position @(j, i)@ in the source.
-}
transpose :: Matrix a -> Matrix a
transpose (Matrix v xs) = Matrix (transposeView v) xs

{- | Share the source vector and make the requested origin local @(0, 0)@.
A rectangle may end exactly at the bottom or right edge.
-}
subMatrix ::
    -- | Zero-based top-left position relative to the current view.
    PixelPos ->
    -- | Positive (height, width) of the crop.
    Shape ->
    -- | Source matrix, possibly cropped or transposed.
    Matrix a ->
    -- | A view, or 'Nothing' for an empty or out-of-bounds rectangle.
    Maybe (Matrix a)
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

{- | Copy one logical row, including through a crop or transpose.
The caller must ensure @0 <= r < rows m@. 'V.generate' supplies valid
column indices even when the source is not contiguous.
-}
unsafeRow :: (V.Unbox a) => Matrix a -> Int -> V.Vector a
unsafeRow m@(Matrix _view _) r = V.generate (viewCols _view) $ \c -> unsafeAt m (PixelPos (r, c))

{- | Apply a length-preserving function to each visible row, from left
to right within the row. A row of an @h@ by @w@ matrix has length @w@.
The result has the same shape, with a fresh row-major layout.

An empty axis preserves both dimensions without calling the function.
Changing the length of any row raises an error, even if the changes
would cancel out across rows.

>>> let m = generate 2 3 (\(PixelPos (i, j)) -> 3 * i + j)
>>> toList (mapRows V.reverse m)
[2,1,0,5,4,3]
-}
mapRows :: (V.Unbox a, V.Unbox b) => (V.Vector a -> V.Vector b) -> Matrix a -> Matrix b
mapRows = mapRowsWith "Data.Matrix.mapRows"

-- Check each vector before concatenation. Checking only the total
-- length would let one short row shift the start of the next row.
mapRowsWith :: (V.Unbox a, V.Unbox b) => String -> (V.Vector a -> V.Vector b) -> Matrix a -> Matrix b
mapRowsWith caller f m
    | h == 0 || w == 0 = Matrix layout V.empty
    | otherwise = Matrix layout (V.concat (map transform [0 .. h - 1]))
  where
    h = rows m
    w = cols m
    layout = rowMajorView h w
    transform i =
        let result = f (unsafeRow m i)
         in if V.length result == w
                then result
                else error (caller ++ ": expected length " ++ show w ++ ", got " ++ show (V.length result) ++ " at index " ++ show i)

{- | Apply a length-preserving function to each logical column, with
samples ordered from top to bottom. The same empty-axis and length
checks as 'mapRows' apply. Both transposes only change the view.

> mapCols f m = transpose (mapRows f (transpose m))

>>> let m = generate 2 3 (\(PixelPos (i, j)) -> 3 * i + j)
>>> toList (mapCols V.reverse m)
[3,4,5,0,1,2]
-}
mapCols :: (V.Unbox a, V.Unbox b) => (V.Vector a -> V.Vector b) -> Matrix a -> Matrix b
mapCols f = transpose . mapRowsWith "Data.Matrix.mapCols" f . transpose
