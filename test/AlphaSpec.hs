module AlphaSpec (tests) where

import Control.Monad (unless)
import Data.BlockView (BlockSize (..))
import Data.Color (Gray (..), RGB (..), WithAlpha (..), YCbCr (..), splitChannels)
import qualified Data.Image as I
import qualified Data.Matrix as M
import Image.Block (reassembleImage, splitImage)

tests :: [(String, IO ())]
tests =
    [
        ( "WithAlpha / reconstruct four distinct nonnumeric fields"
        , do
            let px = WithAlpha (RGB 'r' 'g' 'b') 'a'
            unless (fmap ($ px) (splitChannels id) == px) (fail "RGBA selector order")
        )
    ,
        ( "WithAlpha / Gray plus independent alpha"
        , do
            let sample i = WithAlpha (Gray (2 * i)) (100 - i) :: WithAlpha Gray Int
            unless (sequenceA (splitChannels sample) 7 == WithAlpha (Gray 14) 93) (fail "Gray + alpha")
        )
    ,
        ( "WithAlpha / YCbCr supports signed samples"
        , do
            let px = WithAlpha (YCbCr 10 (-4) 7) 0 :: WithAlpha YCbCr Int
            unless (sequenceA (splitChannels id) px == px) (fail "YCbCr + alpha")
        )
    ,
        ( "WithAlpha / mapPixel can produce a new alpha plane"
        , do
            let src = I.generateImage 2 3 (Gray snd)
                dst = I.mapPixel (\(Gray x) -> WithAlpha (RGB x 7 9) (2 - x)) src
            unless (I.pixelAt dst (1, 2) == Just (WithAlpha (RGB 2 7 9) 0)) (fail "lost hidden RGB")
        )
    ,
        ( "WithAlpha / RGBA survives partial block reassembly"
        , do
            let img = I.generateImage 5 7 (WithAlpha (RGB fst snd (const 77)) (uncurry (+)))
            restored <- either (fail . show) pure (splitImage (BlockSize 3 4) img >>= reassembleImage)
            unless (fmap M.toList (I.channels restored) == fmap M.toList (I.channels img)) (fail "changed planes")
        )
    ,
        ( "WithAlpha / empty grid still has four planes"
        , do
            let img = I.generateImage 0 7 (WithAlpha (RGB fst snd fst) snd)
            out <- either (fail . show) pure (splitImage (BlockSize 3 4) img >>= reassembleImage)
            unless (fmap M.shape (I.channels out) == fmap (const (M.Shape (0, 7))) (I.channels img)) (fail "wrong empty shape")
        )
    ]
