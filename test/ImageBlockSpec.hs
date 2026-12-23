module ImageBlockSpec (tests) where

import Control.Monad (forM_, unless)
import Data.BlockView
import Data.Color (Gray (..), RGB (..), WithAlpha (..))
import qualified Data.Image as I
import qualified Data.Matrix as M
import Image.Block

expect :: (Eq a, Show a) => a -> a -> IO ()
expect x y = unless (x == y) (fail ("expected " ++ show x ++ ", got " ++ show y))

require :: Either BlockError a -> IO a
require = either (fail . show) pure

rgb :: I.ImageOfMatrix RGB Int
rgb = I.generateImage 5 7 (RGB fst snd (\(i, j) -> i * 10 + j))

tests :: [(String, IO ())]
tests =
    [ ( "splitImage / all channels, including alpha, share one partial edge"
      , do
            let img = I.generateImage 5 7 (WithAlpha (RGB fst snd (const 80)) (uncurry (+)))
            v <- require (splitImage (BlockSize 3 4) img)
            edge <- maybe (fail "missing corner") pure (blockAt v (BlockPos (1, 1)))
            expect (2, 3) (I.height edge, I.width edge)
            expect (Just (WithAlpha (RGB 4 6 80) 10)) (I.pixelAt edge (1, 2))
      )
    , ( "reassembleImage / each RGB plane keeps its own view"
      , do
            let m = M.generate 5 6 (\(M.PixelPos (i, j)) -> 10 * i + j)
                crop pos = maybe (fail "invalid crop") pure . M.subMatrix (PixelPos pos) (Shape (3, 4))
            r <- crop (1, 2) m
            g <- crop (2, 1) (M.transpose m)
            b <- crop (0, 0) m
            img <- maybe (fail "invalid channels") pure (I.fromRGB r g b)
            v <- require (splitImage (BlockSize 2 3) img)
            out <- require (reassembleImage v)
            expect (3, 4) (I.height out, I.width out)
            expect (fmap M.toList (I.channels img)) (fmap M.toList (I.channels out))
      )
    , ( "reassembleImage / mapping RGB to Gray per block matches a whole-image map"
      , do
            v <- require (splitImage (BlockSize 3 4) rgb)
            let convert = I.mapPixel (\(RGB r g b) -> Gray (r + g + b))
            out <- require (reassembleImage (fmap convert v))
            expect (5, 7) (I.height out, I.width out)
            expect (fmap M.toList (I.channels (convert rgb))) (fmap M.toList (I.channels out))
      )
    , ( "reassembleImage / empty RGB images preserve shape and channels"
      , forM_ [(0, 0), (0, 5), (7, 0)] $ \(h, w) -> do
            let img = I.generateImage h w (RGB fst snd fst)
            out <- require (splitImage (BlockSize 2 3) img >>= reassembleImage)
            expect (h, w) (I.height out, I.width out)
            expect (RGB [] [] []) (fmap M.toList (I.channels out))
      )
    , ( "reassembleImage / rejects a resized corner"
      , do
            v <- require (splitImage (BlockSize 3 4) rgb)
            let bad = imapBlocks (\p b -> if p == BlockPos (1, 1) then rgb else b) v
            expect (Left (InvalidBlockShape (BlockPos (1, 1)) (Shape (2, 3)) (Shape (5, 7)))) (I.height <$> reassembleImage bad)
      )
    ]
