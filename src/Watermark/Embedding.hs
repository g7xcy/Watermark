{- | Connect the block exercises to RGBA8 images. All functions are pure.
Both writers return the actual 'Plan' for 'extract'. Callers handle PNG
I/O. The decoder needs no original image, but there is no in-band header.
-}
module Watermark.Embedding (
    Picture,
    EmbeddingError (..),
    embedWith,
    embed,
    extract,
) where

import Data.Bifunctor (first)
import Data.BlockView (
    BlockError,
    BlockPos (..),
    BlockSize (..),
    BlockView,
    blockAt,
    imapBlocks,
    reassemble,
    splitBlocks,
 )
import Data.Color (RGBA, WithAlpha (..), YCbCr (..))
import Data.Matrix (Matrix, Shape (..))
import Data.Maybe (fromMaybe)
import Data.Word (Word8)
import Image.ColorSpace (rgbToYCbCr, yCbCrToRGB)
import Image.Quantization (normalize8, quantize8)
import Watermark.Block (carrierSize, embedBlock, extractBlock)
import Watermark.Plan (Plan, PlanError, bitCount, planAuto, planConfig, planShape, planWith)
import Watermark.QIM (Bit, Step)

import qualified Data.Image as I
import qualified Data.Vector as V

-- | Four independent byte planes, with unpremultiplied color.
type Picture = I.ImageOfMatrix RGBA Word8

{- | Shape mismatch carries expected then actual dimensions. A rejected
carrier is a failed operation, never a silently dropped message bit.
-}
data EmbeddingError
    = PlanningFailed PlanError
    | ShapeMismatch Shape Shape
    | GridError BlockError
    | RejectedBlock BlockPos
    | ChannelMismatch
    deriving (Eq, Show)

{- | Choose block dimensions and coefficient spacing explicitly.
See 'planWith' for the AC coordinate policy. Excess bits are rejected.
-}
embedWith :: BlockSize -> Step -> [Bit] -> Picture -> Either EmbeddingError (Picture, Plan)
embedWith size s = writeUsing (planWith size s)

{- | Supply only a finite message and a picture. See 'planAuto' for the
preset order. Keep the returned plan to read the message back.
-}
embed :: [Bit] -> Picture -> Either EmbeddingError (Picture, Plan)
embed = writeUsing planAuto

dimensions :: Picture -> Shape
dimensions img = Shape (I.height img, I.width img)

colors :: Picture -> YCbCr (Matrix Double)
colors = I.channels . I.mapPixel (rgbToYCbCr . fmap normalize8 . colorChannels)

restore :: Picture -> YCbCr (Matrix Double) -> Either EmbeddingError Picture
restore original ycc = do
    color <- maybe (Left ChannelMismatch) Right (I.fromChannels ycc)
    let
        rgb = I.channels (I.mapPixel (fmap quantize8 . yCbCrToRGB) color)
        opacity = alpha (I.channels original)
    maybe (Left ChannelMismatch) Right (I.fromChannels (WithAlpha rgb opacity))

type Grid = BlockView (Matrix Double)

gridFor :: Plan -> Matrix Double -> Either EmbeddingError Grid
gridFor p = first GridError . splitBlocks (carrierSize (planConfig p))

-- A partial final column must not consume a bit from the next row.
fullCols :: Plan -> Int
fullCols p = w `div` bw
    where
        Shape (_, w) = planShape p
        BlockSize _ bw = carrierSize (planConfig p)

-- Called only for indices below bitCount. A nonempty message guarantees
-- at least one complete column by construction of the plan.
onBlock :: Plan -> Grid -> Int -> (Matrix Double -> Maybe a) -> Either EmbeddingError a
onBlock p grid i f =
    let pos = BlockPos (i `divMod` fullCols p)
     in maybe (Left (RejectedBlock pos)) Right (blockAt grid pos >>= f)

writeUsing
    :: (Int -> Shape -> Either PlanError Plan)
    -> [Bit]
    -> Picture
    -> Either EmbeddingError (Picture, Plan)
writeUsing choose bits img = do
    p <- first PlanningFailed (choose (length bits) (dimensions img))
    if bitCount p == 0
        then pure (img, p)
        else do
            let
                channels = colors img
                cfg = planConfig p
            grid <- gridFor p (luma channels)
            let writeAt i b = onBlock p grid i (embedBlock cfg b)
            marked <- V.imapM writeAt (V.fromList bits)
            let
                cols = fullCols p
                replace (BlockPos (r, c)) original
                    | c >= cols = original
                    | otherwise = fromMaybe original (marked V.!? (r * cols + c))
            y <- first GridError (reassemble (imapBlocks replace grid))
            out <- restore img (channels {luma = y})
            pure (out, p)

{- | Decode exactly the recorded number of bits in row-major order.
Matching dimensions do not authenticate the picture or the message.
-}
extract :: Plan -> Picture -> Either EmbeddingError [Bit]
extract p img
    | planShape p /= dimensions img = Left (ShapeMismatch (planShape p) (dimensions img))
    | bitCount p == 0 = Right []
    | otherwise = do
        grid <- gridFor p (luma (colors img))
        let readAt i = onBlock p grid i (extractBlock (planConfig p))
        V.toList <$> V.generateM (bitCount p) readAt
