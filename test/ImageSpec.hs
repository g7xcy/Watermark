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
plane start = M.generate 2 3 (\(M.PixelPos (i, j)) -> fromIntegral (start + 10 * i + j))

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
        ( "splitChannels / RGB projections reconstruct the original pixel"
        , do
            let pixel n = RGB n (n + 10) (n + 20) :: RGB Int
                fs = splitChannels pixel
            forM_ [-2, 0, 7] $ \n -> expect (pixel n) (sequenceA fs n)
        )
    ,
        ( "splitChannels / Gray accepts a non-numeric sample"
        , expect "purple" (gray (splitChannels (Gray . reverse)) "elprup")
        )
    ,
        ( "splitChannels / YCbCr keeps the chroma selectors distinct"
        , do
            let fs = splitChannels id
                px = YCbCr 'Y' 'B' 'R'
            expect px (fmap ($ px) fs)
        )
    ,
        ( "mapPixel / combines RGB8 into Gray Word16 without losing precision"
        , do
            img <- require (I.fromChannels rgb)
            let combine p = Gray (sum (fmap fromIntegral p) :: Word16)
                out = I.mapPixel combine img
            expect (2, 3) (I.height out, I.width out)
            expect (Gray [150, 153, 156, 180, 183, 186]) (fmap M.toList (I.channels out))
            bright <- require (I.fromChannels (RGB (plane 200) (plane 200) (plane 200)))
            expect (Just (Gray 600)) (I.pixelAt (I.mapPixel combine bright) (0, 0))
        )
    ,
        ( "mapPixel / expands Gray to three independent output channels"
        , do
            let img = I.generateImage 1 3 (Gray snd)
                out = I.mapPixel (\(Gray x) -> YCbCr x (x + 10) (20 - x)) img
            expect (YCbCr [0, 1, 2] [10, 11, 12] [20, 19, 18]) (fmap M.toList (I.channels out))
        )
    ,
        ( "mapPixel / identity preserves transposed and cropped pixels"
        , do
            planes <- require (traverse (M.subMatrix (M.PixelPos (1, 0)) (M.Shape (2, 2)) . M.transpose) rgb)
            img <- require (I.fromChannels planes)
            let out = I.mapPixel id img
            expect (2, 2) (I.height out, I.width out)
            expect (fmap M.toList planes) (fmap M.toList (I.channels out))
        )
    ,
        ( "mapPixel / reads alpha and boxed samples from a custom plane"
        , do
            img <- require (I.fromChannels (WithAlpha (Gray (One "abc")) (One "defgh")))
            let convert (WithAlpha (Gray x) a) = RGB (length x) (length a) (length (x ++ a))
            expect (Just (RGB 3 5 8)) (I.pixelAt (I.mapPixel convert img) (0, 0))
        )
    ,
        ( "mapPixel / empty images preserve both dimensions without calling the mapper"
        , forM_ [(0, 0), (0, 5), (3, 0)] $ \(h, w) -> do
            let img = I.generateImage h w (Gray fst)
                out = I.mapPixel (\_ -> error "mapped an empty image") img :: I.ImageOfMatrix RGB Word8
            expect (h, w) (I.height out, I.width out)
            expect (RGB [] [] []) (fmap M.toList (I.channels out))
        )
    ,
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
            expect (Just 62) (M.at (green (I.channels img)) (M.PixelPos (1, 2)))
        )
    ,
        ( "generateImage / RGB planes share a 2x3 shape and use (row, column)"
        , do
            let img = I.generateImage 2 3 (RGB fst snd (const 255))
                planes = I.channels img
            expect (2, 3) (I.height img, I.width img)
            expect (RGB (M.Shape (2, 3)) (M.Shape (2, 3)) (M.Shape (2, 3))) (fmap M.shape planes)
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
                img = I.generateImage 3 2 fs :: I.ImageOfMatrix YCbCr Double
            forM_ [(i, j) | i <- [0 .. 2], j <- [0 .. 1]] $ \pos ->
                expect (Just (fmap ($ pos) fs)) (I.pixelAt img pos)
        )
    ,
        ( "generateImage / zero dimensions preserve shape without sampling"
        , forM_ [(0, 0), (0, 3), (2, 0)] $ \(h, w) -> do
            let sample _ = error "sampled an empty image" :: Word8
                img = I.generateImage h w (Gray sample)
            expect (h, w) (I.height img, I.width img)
            expect (Gray (M.Shape (h, w))) (fmap M.shape (I.channels img))
            expect (Gray []) (fmap M.toList (I.channels img))
            expect Nothing (I.pixelAt img (0, 0))
        )
    ,
        ( "subImage / bottom-right crop reports the extent of every RGBA plane"
        , do
            let img = I.generateImage 5 7 (WithAlpha (RGB fst snd (const 80)) (uncurry (+)))
            edge <- require (I.subImage (M.PixelPos (3, 4)) (M.Shape (2, 3)) img)
            expect (2, 3) (I.height edge, I.width edge)
            forM_ (I.channels edge) $ expect (M.Shape (2, 3)) . M.shape
            expect (Just (WithAlpha (RGB 3 4 80) 7)) (I.pixelAt edge (0, 0))
            expect (Just (WithAlpha (RGB 4 6 80) 10)) (I.pixelAt edge (1, 2))
            expect Nothing (I.pixelAt edge (2, 0))
            expect Nothing (I.pixelAt edge (0, 3))
        )
    ,
        ( "unsafeSubImage / interior crop bounds hide adjacent source pixels"
        , do
            let img = I.generateImage 5 7 (Gray (\(i, j) -> 10 * i + j))
                out = I.unsafeSubImage (M.PixelPos (1, 2)) (M.Shape (2, 3)) img
            expect (2, 3) (I.height out, I.width out)
            expect (Gray (M.Shape (2, 3))) (fmap M.shape (I.channels out))
            expect (Gray [12, 13, 14, 22, 23, 24]) (fmap M.toList (I.channels out))
            expect Nothing (I.pixelAt out (0, 3))
            expect Nothing (I.pixelAt out (2, 0))
        )
    ,
        ( "subImage and unsafeSubImage / every valid rectangle of a 3x4 RGBA image"
        , do
            let img = I.generateImage 3 4 (WithAlpha (RGB fst snd (uncurry (-))) (uncurry (+)))
            forM_ [(i, j) | i <- [0 .. 2], j <- [0 .. 3]] $ \(i, j) ->
                forM_ [(h, w) | h <- [1 .. 3 - i], w <- [1 .. 4 - j]] $ \(h, w) -> do
                    let origin = M.PixelPos (i, j)
                        size = M.Shape (h, w)
                    checked <- require (I.subImage origin size img)
                    forM_ [checked, I.unsafeSubImage origin size img] $ \out -> do
                        expect (h, w) (I.height out, I.width out)
                        forM_ (I.channels out) $ expect size . M.shape
                        forM_ [(x, y) | x <- [0 .. h - 1], y <- [0 .. w - 1]] $ \(x, y) ->
                            expect (I.pixelAt img (i + x, j + y)) (I.pixelAt out (x, y))
        )
    ,
        ( "subImage / rejects invalid origins, extents and overflowing endpoints"
        , do
            img <- require (I.fromChannels rgb)
            let invalid =
                    [ ((-1, 0), (1, 1))
                    , ((0, -1), (1, 1))
                    , ((2, 0), (1, 1))
                    , ((0, 3), (1, 1))
                    , ((0, 0), (0, 1))
                    , ((0, 0), (1, 0))
                    , ((0, 0), (-1, 1))
                    , ((0, 0), (1, -1))
                    , ((1, 0), (2, 1))
                    , ((0, 2), (1, 2))
                    , ((1, 0), (maxBound, 1))
                    , ((0, 1), (1, maxBound))
                    , ((minBound, 0), (1, 1))
                    , ((0, maxBound), (1, 1))
                    ]
            forM_ invalid $ \(origin, size) ->
                unless (isNothing (I.subImage (M.PixelPos origin) (M.Shape size) img)) $
                    fail ("unexpected crop " ++ show (origin, size))
        )
    ,
        ( "subImage / no nonempty crop fits an empty image"
        , forM_ [(0, 0), (0, 3), (2, 0)] $ \(h, w) -> do
            let img = I.generateImage h w (Gray fst)
            expect True (isNothing (I.subImage (M.PixelPos (0, 0)) (M.Shape (1, 1)) img))
        )
    ,
        ( "subImage and unsafeSubImage / nested crops respect each plane's stride and parent bounds"
        , do
            let grid = M.generate 5 5 (\(M.PixelPos (i, j)) -> 10 * i + j)
            img <- require (I.fromRGB grid (M.transpose grid) (M.mapMatrix (+ 100) grid))
            parent <- require (I.subImage (M.PixelPos (1, 1)) (M.Shape (3, 3)) img)
            let origin = M.PixelPos (1, 0)
                size = M.Shape (1, 2)
            checked <- require (I.subImage origin size parent)
            forM_ [checked, I.unsafeSubImage origin size parent] $ \out -> do
                expect (1, 2) (I.height out, I.width out)
                expect (RGB [21, 22] [12, 22] [121, 122]) (fmap M.toList (I.channels out))
            -- This rectangle fits the underlying grid but extends outside the parent.
            expect True (isNothing (I.subImage (M.PixelPos (2, 2)) (M.Shape (2, 2)) parent))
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
            let grid = M.generate 4 5 (\(M.PixelPos (i, j)) -> 10 * i + j)
            r <- require (M.subMatrix (M.PixelPos (1, 2)) (M.Shape (2, 3)) grid)
            g <- require (M.subMatrix (M.PixelPos (0, 1)) (M.Shape (2, 3)) (M.transpose grid))
            let b = M.generate 2 3 (\(M.PixelPos (i, j)) -> 100 + 3 * i + j)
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
                img = I.generateImage 1 2 fs :: I.ImageOfMatrix RGBA Word8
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
            cropped <- require (traverse (M.subMatrix (M.PixelPos (1, 0)) (M.Shape (2, 2)) . M.transpose) rgb)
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
