{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE MultiParamTypeClasses #-}

module ImageSpec (tests) where

import Control.Monad (unless)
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
        ( "Image / alternative plane and non-Unbox samples"
        , do
            img <- require (I.fromChannels (WithAlpha (Gray (One "gray")) (One "alpha")))
            expect (Just (WithAlpha (Gray "gray") "alpha")) (I.pixelAt img (0, 0))
        )
    ]
