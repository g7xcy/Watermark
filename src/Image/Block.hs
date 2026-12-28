-- | Apply the same block layout to all channels of a planar image.
module Image.Block (
    splitImage,
    reassembleImage,
) where

import Data.BlockView (BlockError (..), BlockSize, BlockView, generateBlocks, reassemble)
import Data.Color (ColorModel, splitChannels)
import Data.Image (ImageOfMatrix, channels, fromChannels, height, unsafeSubImage, width)
import Data.Matrix (Shape (..))
import Data.Vector.Unboxed (Unbox)

{- | Split the image into views that share each channel's storage.
'generateBlocks' supplies a valid origin and extent to 'unsafeSubImage'.
All channels, including alpha, receive the same rectangle. Each plane
keeps its own mapping to the underlying vector.

For a 5×7 source and 3×4 blocks, the image at grid position @(1, 1)@
has size 2×3. Its pixel @(0, 0)@ reads source pixel @(3, 4)@.
-}
splitImage
    :: (Traversable color)
    => BlockSize
    -- ^ Nominal block height and width in pixels.
    -> ImageOfMatrix color a
    -- ^ Source image with a common logical shape across channels.
    -> Either BlockError (BlockView (ImageOfMatrix color a))
    -- ^ A grid of image views, or the layout error from 'generateBlocks'.
splitImage blockSize img =
    let f origin extent = unsafeSubImage origin extent img
     in generateBlocks blockSize (Shape (height img, width img)) f

{- | Reconstruct an image one channel at a time. Each grid cell contains
a whole image block. To use 'reassemble', collect the same channel
across all cells, keeping the grid layout intact.

For RGB, the red output plane comes from the red matrix of every block:

> redView = fmap (red . channels) imgView
> redPlane = reassemble redView

'splitChannels' supplies all the projections from the output 'ColorModel'.
This also works for an empty grid, where there is no first block to inspect.
Each output plane retains the original dimensions, including any zero axis.

'traverse' propagates the first 'reassemble' failure in channel order.
'InvalidChannelLayout' means that 'fromChannels' rejected the assembled
planes after every channel had been reconstructed.
-}
reassembleImage
    :: (ColorModel color, Traversable color, Unbox a)
    => BlockView (ImageOfMatrix color a)
    -- ^ Image blocks with the expected extent at each grid position.
    -> Either BlockError (ImageOfMatrix color a)
    -- ^ An image at the original size, or a block or channel layout error.
reassembleImage imgView = do
    -- Specialize splitChannels :: (p -> color b) -> color (p -> b)
    -- with p = ImageOfMatrix color a and b = Matrix a.
    --
    -- channels   :: ImageOfMatrix color a -> color (Matrix a)
    -- extractors :: color (ImageOfMatrix color a -> Matrix a)
    --
    -- For RGB, extractors = RGB (red . channels)
    --                           (green . channels)
    --                           (blue . channels)
    -- Each function selects one plane from a single image block.
    let
        extractors = splitChannels channels

        -- The outer fmap visits the functions in the color layout.
        -- The inner fmap applies one function across the block grid.
        -- Expanded: fmap (\extract -> fmap extract imgView) extractors
        --
        -- channelViews :: color (BlockView (Matrix a))
        channelViews = fmap (`fmap` imgView) extractors

    -- After traversal succeeds, planes :: color (Matrix a).
    planes <- traverse reassemble channelViews
    maybe (Left InvalidChannelLayout) Right (fromChannels planes)
