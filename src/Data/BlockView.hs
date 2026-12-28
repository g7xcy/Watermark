{-# LANGUAGE DeriveFunctor #-}
{-# LANGUAGE ScopedTypeVariables #-}

{- | A grid is the two-dimensional layout obtained by treating each
non-overlapping block of the source matrix as one cell.

For a 5×7 source and @BlockSize 3 4@, each letter on the left labels
the block containing that pixel. On the right each letter occurs once.

> Source (5 × 7)       Grid (2 × 2)
> A A A A B B B
> A A A A B B B        A B
> A A A A B B B   ->   C D
> C C C C D D D
> C C C C D D D

All positions are zero-based, row first. The right and bottom edges keep
the remaining pixels without padding or dropping them.

> Block   Grid position   Pixel origin   Actual size
> A       (0, 0)          (0, 0)         (3, 4)
> B       (0, 1)          (0, 4)         (3, 3)
> C       (1, 0)          (3, 0)         (2, 4)
> D       (1, 1)          (3, 4)         (2, 3)

For example, @blockAt view (BlockPos (1, 1))@ selects D. Its first pixel is at
source row 3, column 4. Only 2 rows and 3 columns remain there.
-}
module Data.BlockView (
    BlockPos (..),
    PixelPos (..),
    Shape (..),
    GridShape (..),
    BlockSize (..),
    BlockError (..),
    BlockView,
    originalShape,
    blockSize,
    gridShape,
    generateBlocks,
    splitBlocks,
    blockAt,
    imapBlocks,
    memoizeView,
    reassemble,
) where

import Control.Monad (forM_)
import Control.Monad.ST (ST, runST)
import Data.Bifunctor (bimap)
import Data.Cache.Memoizer (Memoizer)
import Data.Matrix (Matrix, PixelPos (..), Shape (..), unsafeSubMatrix)

import qualified Data.Matrix as M
import qualified Data.Vector.Unboxed as V
import qualified Data.Vector.Unboxed.Mutable as MV

-- | Combine corresponding axes independently, e.g. clip height and width with @min@.
zipWithPair :: (a -> b -> c) -> (a, a) -> (b, b) -> (c, c)
zipWithPair f (x, y) = bimap (f x) (f y)

{- | Zero-based @(block row, block column)@ within 'gridShape'.
Moving one column to the right advances by one whole block.
In the example, @(0, 1)@ selects B, whose pixel origin is @(0, 4)@.
-}
newtype BlockPos = BlockPos (Int, Int)
    deriving (Eq, Ord, Show)

-- | Number of block rows and columns, counting partial blocks.
newtype GridShape = GridShape (Int, Int)
    deriving (Eq, Show)

-- | Nominal block height and width. Both must be positive.
data BlockSize = BlockSize !Int !Int
    deriving (Eq, Show)

-- | Invalid grid dimensions, block extents or output channel layout.
data BlockError
    = -- | The requested block height or width is nonpositive.
      InvalidBlockSize BlockSize
    | -- | The source has a negative dimension or cannot describe the result buffer.
      InvalidShape Shape
    | -- | The number of source pixels exceeds the range of 'Int'.
      SizeOverflow
    | -- | Grid position, expected extent and actual extent.
      InvalidBlockShape BlockPos Shape Shape
    | -- | The reconstructed planes cannot form a nonempty layout of equal shapes.
      InvalidChannelLayout
    deriving (Eq, Show)

{- | A coordinate function and its layout. Mapping changes the values only.
The grid describes where blocks lie. Its lookup function supplies the value
at each t'BlockPos', which can be a matrix, an image or a computed statistic.
Use 'blockAt' for bounds-checked access.
-}
data BlockView a = BlockView
    { originalShape :: !Shape
    -- ^ Original source dimensions, including any zero dimension.
    , blockSize :: !BlockSize
    -- ^ Nominal dimensions, including when the source fits in a smaller block.
    , gridShape :: !GridShape
    {- ^ @(block rows, block columns)@. Divide each source dimension by the
    corresponding nominal block dimension and round up independently.
    A partial block counts as one. A zero-length axis has zero blocks.
    The example gives @(ceiling (5 / 3), ceiling (7 / 4)) = (2, 2)@.
    -}
    , get :: BlockPos -> a
    {- ^ Internal lookup for a valid grid position. The function can compute
    a block on demand. Sharing results across lookups depends on the memoizer.
    -}
    }
    deriving (Functor)

{- | Calculate the pixel origin and actual extent of a block.
The caller must supply a valid block position.

For a 5x7 source with 3x4 blocks, the bottom-right block
starts at (3, 4) and has an actual shape of (2, 3).

>>> blockRegion (BlockSize 3 4) (Shape (5, 7)) (BlockPos (1, 1))
(PixelPos (3,4),Shape (2,3))
-}
blockRegion
    :: BlockSize
    -- ^ Nominal block dimensions.
    -> Shape
    -- ^ Original matrix dimensions.
    -> BlockPos
    -- ^ Position in the block grid.
    -> (PixelPos, Shape)
    -- ^ Pixel origin and actual block dimensions.
blockRegion (BlockSize h w) (Shape (r, c)) (BlockPos (i, j)) =
    let
        originPos@(originR, originC) = (i * h, j * w)
        actualShape = zipWithPair min (h, w) (r - originR, c - originC)
     in
        (PixelPos originPos, Shape actualShape)

{- | Build a grid of non-overlapping blocks. Construction and metadata
access leave the block values unevaluated. If either source dimension
is zero, the grid has no valid positions.

For a 5×7 image split into 3×4 blocks, looking up the bottom-right block
at @BlockPos (1, 1)@ supplies these arguments to the callback:

> f (PixelPos (3, 4)) (Shape (2, 3))
-}
generateBlocks
    :: BlockSize
    {- ^ Nominal block size in pixels, e.g. @BlockSize 3 4@ for 3 rows
    and 4 columns. Both dimensions must be positive.
    -}
    -> Shape
    -- ^ Full source dimensions in pixels, e.g. @Shape (height img, width img)@.
    -> (PixelPos -> Shape -> a)
    {- ^ Build one value with @f origin extent@. The t'PixelPos' is the
    zero-based top-left (row, column) in the source. The t'Shape' is the
    actual (height, width), clipped at the bottom and right edges.
    -}
    -> Either BlockError (BlockView a)
    {- ^ A view of the generated values, or an error for a nonpositive
    block size, a negative source dimension or an area that overflows 'Int'.
    -}
generateBlocks blockShape@(BlockSize h w) sourceShape@(Shape (r, c)) f
    | h <= 0 || w <= 0 = Left (InvalidBlockSize blockShape)
    | r < 0 || c < 0 = Left (InvalidShape sourceShape)
    | toInteger r * toInteger c > toInteger (maxBound :: Int) = Left SizeOverflow
    | otherwise =
        -- Avoid overflowing the numerator in (x + y - 1) div y.
        let
            ceilDiv :: Int -> Int -> Int
            ceilDiv x y = let (_q, _r) = divMod x y in _q + if _r > 0 then 1 else 0
            _gridShape = GridShape (ceilDiv r h, ceilDiv c w)
            _get = uncurry f . blockRegion blockShape sourceShape
         in
            Right
                BlockView
                    { originalShape = sourceShape
                    , blockSize = blockShape
                    , gridShape = _gridShape
                    , get = _get
                    }

{- | Split a matrix into non-overlapping views that share its backing vector.
Each lookup uses the logical coordinates of the source, even after a crop
or transpose.

Safety: 'generateBlocks' validates the block size and source shape up front.
For every in-bounds grid position, it computes an origin inside the matrix
and limits each extent to the space remaining on that axis. This satisfies
the preconditions of 'unsafeSubMatrix' without repeating the crop checks.

'blockAt' checks the grid position before calling the internal lookup.
Keep the grid dimensions consistent with that lookup. Enlarging 'gridShape'
by record update would invalidate this guarantee.
-}
splitBlocks :: BlockSize -> Matrix a -> Either BlockError (BlockView (Matrix a))
splitBlocks blockShape m = generateBlocks blockShape (M.shape m) (\origin extent -> unsafeSubMatrix origin extent m)

{- | Check both block coordinates against 'gridShape' before using the
unchecked lookup. Return 'Nothing' outside the grid without demanding a block.
-}
blockAt :: BlockView a -> BlockPos -> Maybe a
blockAt (BlockView _ _ (GridShape (r, c)) _get) pos@(BlockPos (i, j))
    | i < 0 || j < 0 = Nothing
    | i >= r || j >= c = Nothing
    | otherwise = Just (_get pos)

{- | Map lazily with a zero-based grid position. The callback sees a block
index such as @(1, 1)@ even if its first pixel is at @(3, 4)@.
-}
imapBlocks :: (BlockPos -> a -> b) -> BlockView a -> BlockView b
imapBlocks f v = v {get = f <*> get v}

{- | Wrap the lookup function once. To share a transform, memoize after mapping.
For a grid memoizer, use @memoizeView (gridCache (gridShape v)) v@.
Reuse the returned view across lookups. Mapping after memoization
shares the input blocks but may repeat the transformation.
-}
memoizeView :: Memoizer BlockPos a -> BlockView a -> BlockView a
memoizeView memo v = v {get = memo (get v)}

{- | Check every block against its expected extent, including partial edges.
Report the first mismatch in row-major order. Reconstruct the original shape,
even for empty grids. Avoid recomputing a transformed block for every pixel.
-}
reassemble :: (V.Unbox a) => BlockView (Matrix a) -> Either BlockError (Matrix a)
reassemble view = runST $ do
    let
        Shape (rows, cols) = originalShape view
        GridShape (r, c) = gridShape view
        positions = liftA2 (curry BlockPos) [0 .. r - 1] [0 .. c - 1]
    target <- MV.new (rows * cols)
    let step pos next =
            case validateBlock view pos of
                Left err -> pure (Left err)
                Right (originPos, block) -> writeBlock target cols originPos block >> next
    result <- foldr step (pure $ Right ()) positions
    case result of
        Left err -> pure (Left err)
        Right () -> do
            pixels <- V.freeze target
            pure $ maybe (Left $ InvalidShape (originalShape view)) Right $ M.fromVector rows cols pixels

{- | For a valid grid position, use blockRegion to find the pixel origin
and expected shape. Compare with M.shape block and return the
same block on success, or InvalidBlockShape pos expected actual.
-}
validateBlock :: BlockView (Matrix a) -> BlockPos -> Either BlockError (PixelPos, Matrix a)
validateBlock view pos =
    let
        (pixelPos, expectedShape) = blockRegion (blockSize view) (originalShape view) pos
        block = get view pos
        actualShape = M.shape block
     in
        if actualShape /= expectedShape
            then Left $ InvalidBlockShape pos expectedShape actualShape
            else Right (pixelPos, block)

-- | Copy a validated block at its pixel origin using the destination row stride.
writeBlock
    :: forall a s
     . (MV.Unbox a)
    => MV.MVector s a
    -- ^ Destination buffer for the full matrix.
    -> Int
    -- ^ Number of columns in the destination, used as the row stride.
    -> PixelPos
    -- ^ Top-left destination pixel.
    -> Matrix a
    -- ^ Block already checked against its expected extent.
    -> ST s ()
    -- ^ Write all visible elements into the destination rectangle.
writeBlock v originCols (PixelPos (blockI, blockJ)) subMatrix =
    let
        getIndex :: (Int, Int) -> Int
        getIndex (x, y) = (blockI + x) * originCols + (blockJ + y)
        getValue :: (Int, Int) -> a
        getValue = M.unsafeAt subMatrix . PixelPos
        Shape (i, j) = M.shape subMatrix
        pos = liftA2 (,) [0 .. i - 1] [0 .. j - 1]
     in
        forM_ pos (liftA2 (MV.write v) getIndex getValue)
