{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE MultiParamTypeClasses #-}

module ImageSpec (tests) where

import Control.Monad (forM_, unless)
import Data.Color
import qualified Data.Image as I
import qualified Data.Matrix as M
import Data.Maybe (isNothing)
import Data.Word (Word16, Word8)

expect :: (Eq a, Show a) => a -> a -> IO ()
expect expected actual =
    unless (expected == actual) $
        fail ("expected " ++ show expected ++ ", got " ++ show actual)

require :: Maybe a -> IO a
require = maybe (fail "expected Just, got Nothing") pure

plane :: Int -> M.Matrix Word8
plane start = M.generate 2 3 (\(i, j) -> fromIntegral (start + 10 * i + j))

rgb :: RGB (M.Matrix Word8)
rgb = RGB (plane 0) (plane 50) (plane 100)

-- An independent test backend, with no Unbox requirement on samples.
newtype One a = One a

instance I.Plane One a where
    planeShape _ = (1, 1)
    sampleAt (One x) (0, 0) = Just x
    sampleAt _ _ = Nothing
    unsafeSampleAt (One x) (0, 0) = x
    unsafeSampleAt _ _ = error "One: coordinate outside the test plane"

tests :: [(String, IO ())]
tests =
    [
        ( "Color / traverse preserves RGB and alpha order"
        , do
            let rgba = WithAlpha (RGB 1 2 3) 4 :: RGBA Int
            expect [1, 2, 3, 4] (foldr (:) [] rgba)
            expect (Just rgba) (traverse Just rgba)
            expect Nothing (traverse (\x -> if x == 4 then Nothing else Just x) rgba)
        )
    ,
        ( "Image / RGB8 uses (row, col) and reports (height, width)"
        , do
            img <- require (I.fromChannels rgb)
            expect (2, 3) (I.height img, I.width img)
            expect (Just (RGB 12 62 112)) (I.pixelAt img (1, 2))
            expect (Just 62) (M.at (green (I.channels img)) (1, 2))
        )
    ,
        ( "generateImage / RGB planes share a 2x3 shape and use (row, column)"
        , do
            let img = I.generateImage 2 3 (RGB fst snd (const 255))
                planes = I.channels img
            expect (2, 3) (I.height img, I.width img)
            expect (RGB (2, 3) (2, 3) (2, 3)) (fmap M.shape planes)
            expect [0, 0, 0, 1, 1, 1] (M.toList (red planes))
            expect [0, 1, 2, 0, 1, 2] (M.toList (green planes))
            expect (Just (RGB 1 2 255)) (I.pixelAt img (1, 2))
            expect Nothing (I.pixelAt img (0, 3))
            expect Nothing (I.pixelAt img (2, 0))
        )
    ,
        ( "generateImage / Gray retains 16-bit samples in a single column"
        , do
            let sample (i, _) = 65535 - fromIntegral i :: Word16
                img = I.generateImage 3 1 (Gray sample)
            expect (Gray [65535, 65534, 65533]) (fmap M.toList (I.channels img))
        )
    ,
        ( "generateImage / alpha varies independently of RGB"
        , do
            let fs = WithAlpha (RGB (const 10) (const 20) (const 30)) snd
                img = I.generateImage 1 2 fs
            expect (Just (WithAlpha (RGB 10 20 30) 0)) (I.pixelAt img (0, 0))
            expect (Just (WithAlpha (RGB 10 20 30) 1)) (I.pixelAt img (0, 1))
        )
    ,
        ( "generateImage / each YCbCr sampler sees the same pixel coordinates"
        , do
            let fs = YCbCr (fromIntegral . uncurry (-)) (const 0.25) (const (-0.5))
                img = I.generateImage 3 2 fs :: I.Image YCbCr Double
            forM_ [(i, j) | i <- [0 .. 2], j <- [0 .. 1]] $ \pos ->
                expect (Just (fmap ($ pos) fs)) (I.pixelAt img pos)
        )
    ,
        ( "generateImage / zero dimensions preserve shape without sampling"
        , forM_ [(0, 0), (0, 3), (2, 0)] $ \(h, w) -> do
            let sample _ = error "sampled an empty image" :: Word8
                img = I.generateImage h w (Gray sample)
            expect (h, w) (I.height img, I.width img)
            expect (Gray (h, w)) (fmap M.shape (I.channels img))
            expect (Gray []) (fmap M.toList (I.channels img))
            expect Nothing (I.pixelAt img (0, 0))
        )
    ,
        ( "unsafeSampleAt / follows the logical coordinates of a transposed plane"
        , do
            let p = M.transpose (plane 20)
            forM_ [(i, j) | i <- [0 .. 2], j <- [0 .. 1]] $ \(i, j) -> do
                let x = I.unsafeSampleAt p (i, j)
                expect (fromIntegral (20 + 10 * j + i)) x
                expect (Just x) (I.sampleAt p (i, j))
        )
    ,
        ( "unsafePixelAt / respects each channel's offset and stride"
        , do
            let grid = M.generate 4 5 (\(i, j) -> 10 * i + j)
            r <- require (M.subMatrix (1, 2) (2, 3) grid)
            g <- require (M.subMatrix (0, 1) (2, 3) (M.transpose grid))
            let b = M.generate 2 3 (\(i, j) -> 100 + 3 * i + j)
            img <- require (I.fromRGB r g b)
            forM_ [(i, j) | i <- [0, 1], j <- [0 .. 2]] $ \(i, j) -> do
                let px = I.unsafePixelAt img (i, j)
                expect (RGB (12 + 10 * i + j) (10 + 10 * j + i) (100 + 3 * i + j)) px
                expect (Just px) (I.pixelAt img (i, j))
        )
    ,
        ( "unsafePixelAt / reads all RGBA channels even at zero alpha"
        , do
            let fs = WithAlpha (RGB (const 255) (const 128) (const 7)) (fromIntegral . snd)
                img = I.generateImage 1 2 fs :: I.Image RGBA Word8
            expect (WithAlpha (RGB 255 128 7) 0) (I.unsafePixelAt img (0, 0))
            expect (WithAlpha (RGB 255 128 7) 1) (I.unsafePixelAt img (0, 1))
        )
    ,
        ( "Image / rejects equal area but unequal shapes"
        , do
            let r = plane 0
            expect True (isNothing (I.fromRGB r (M.transpose r) r))
        )
    ,
        ( "Image / rejects mismatched alpha"
        , do
            let a = M.generate 2 2 (const 255)
            expect True (isNothing (I.fromChannels (WithAlpha rgb a)))
        )
    ,
        ( "Image / refuses a color model with no channels"
        , expect True (isNothing (I.fromChannels ([] :: [M.Matrix Word8])))
        )
    ,
        ( "Image / RGBA preserves hidden RGB values under zero alpha"
        , do
            img <- require (I.fromChannels (WithAlpha rgb (M.generate 2 3 (const 0))))
            expect (Just (WithAlpha (RGB 1 51 101) 0)) (I.pixelAt img (0, 1))
        )
    ,
        ( "Image / Gray Word16 and out-of-bounds coordinates"
        , do
            img <- require (I.fromChannels (Gray (M.generate 1 2 (const (65535 :: Word16)))))
            expect (Just (Gray 65535)) (I.pixelAt img (0, 1))
            mapM_ (expect Nothing . I.pixelAt img) [(0, 2), (1, 0), (-1, 0), (0, -1)]
        )
    ,
        ( "Image / YCbCr Double accepts a full-resolution luma channel"
        , do
            let p x = M.generate 2 3 (const x)
            img <- require (I.fromChannels (YCbCr (p (0.25 :: Double)) (p 0.5) (p 0.75)))
            expect (Just (YCbCr 0.25 0.5 0.75)) (I.pixelAt img (1, 0))
        )
    ,
        ( "Image / views preserve logical pixel order across a type change"
        , do
            cropped <- require (traverse (M.subMatrix (1, 0) (2, 2) . M.transpose) rgb)
            img <- require (I.fromChannels cropped)
            let out = I.mapImage (fromIntegral :: Word8 -> Double) img
            expect (2, 2) (I.height out, I.width out)
            expect (Just (RGB 11 61 111)) (I.pixelAt out (0, 1))
            expect [1, 11, 2, 12] (M.toList (red (I.channels out)))
        )
    ,
        ( "Image / empty planes retain width and contain no pixels"
        , do
            img <- require (I.fromChannels (Gray (M.generate 0 5 (const (0 :: Word8)))))
            expect (0, 5) (I.height img, I.width img)
            expect Nothing (I.pixelAt img (0, 0))
        )
    ,
        ( "unsafePixelAt / supports a non-matrix backend and boxed samples"
        , do
            img <- require (I.fromChannels (Gray (One "sample")))
            expect (Gray "sample") (I.unsafePixelAt img (0, 0))
        )
    ,
        ( "Image / alternative plane and non-Unbox samples"
        , do
            img <- require (I.fromChannels (WithAlpha (Gray (One "gray")) (One "alpha")))
            expect (Just (WithAlpha (Gray "gray") "alpha")) (I.pixelAt img (0, 0))
        )
    ]
