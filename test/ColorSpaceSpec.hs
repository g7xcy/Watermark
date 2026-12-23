module ColorSpaceSpec (tests) where

import Control.Monad (forM_, unless)
import Data.Color (Gray (..), RGB (..), YCbCr (..))
import Data.Foldable (toList)
import qualified Data.Image as I
import Data.Word (Word8)
import Image.ColorSpace

-- Allow six-decimal matrix coefficients, but catch intermediate byte rounding.
check :: String -> [Double] -> [Double] -> IO ()
check label expected actual =
    unless (length expected == length actual && and (zipWith close expected actual)) $
        fail (label ++ ": expected " ++ show expected ++ ", got " ++ show actual)
  where
    close x y = abs (x - y) <= 2e-6

-- ITU-R BT.601 normalized signals before coding. Fixed vectors test each
-- direction independently, including the signs and order of Cb and Cr.
samples :: [(RGB Double, YCbCr Double)]
samples =
    [ (RGB 0 0 0, YCbCr 0 0 0)
    , (RGB 1 1 1, YCbCr 1 0 0)
    , (RGB 1 0 0, YCbCr 0.299 (-0.168735892) 0.5)
    , (RGB 0 1 0, YCbCr 0.587 (-0.331264108) (-0.418687589))
    , (RGB 0 0 1, YCbCr 0.114 0.5 (-0.081312411))
    , (RGB 0.6 0.2 0.8, YCbCr 0.388 0.232505643 0.151212553)
    , (RGB 1 0.5 0, YCbCr 0.5925 (-0.334367946) 0.290656205)
    ]

tests :: [(String, IO ())]
tests =
    [
        ( "rgbToYCbCr / black, white, primaries, purple and orange"
        , forM_ samples $ \(rgb, ycc) ->
            check (show rgb) (toList ycc) (toList (rgbToYCbCr rgb))
        )
    ,
        ( "yCbCrToRGB / independent reference values"
        , forM_ samples $ \(rgb, ycc) ->
            check (show ycc) (toList rgb) (toList (yCbCrToRGB ycc))
        )
    ,
        ( "rgbToYCbCr / all 256 neutral levels have zero chroma"
        , forM_ [0 .. 255 :: Int] $ \i -> do
            let v = fromIntegral i / 255
            check (show i) [v, 0, 0] (toList (rgbToYCbCr (RGB v v v)))
        )
    ,
        ( "yCbCrToRGB / preserves values outside the RGB gamut"
        , check
            "unclipped RGB"
            [-0.201, 0.685, 1.386]
            (toList (yCbCrToRGB (YCbCr 0.5 0.5 (-0.5))))
        )
    ,
        ( "rgbToGray / uses the reference luma for each colour"
        , forM_ samples $ \(rgb, ycc) ->
            check (show rgb) [luma ycc] [gray (rgbToGray rgb)]
        )
    ,
        ( "grayToRGB / copies every Word8 level exactly"
        , forM_ [minBound .. maxBound :: Word8] $ \x ->
            unless (grayToRGB (Gray x) == RGB x x x) $
                fail ("wrong replication at " ++ show x)
        )
    ,
        ( "RGB round trip / 17 levels per channel including both endpoints"
        , let levels = [0, 1 / 16 .. 1]
           in forM_ [RGB r g b | r <- levels, g <- levels, b <- levels] $ \rgb ->
                check (show rgb) (toList rgb) (toList (yCbCrToRGB (rgbToYCbCr rgb)))
        )
    ,
        ( "YCbCr round trip / signed chroma survives RGB conversion"
        , let levels = [-0.5, -0.25, 0, 0.25, 0.5]
           in forM_ [YCbCr y cb cr | y <- [0, 0.5, 1], cb <- levels, cr <- levels] $ \ycc ->
                check (show ycc) (toList ycc) (toList (rgbToYCbCr (yCbCrToRGB ycc)))
        )
    ,
        ( "mapPixel / grayscale and luma agree at every position of a 2x3 image"
        , do
            let fs = RGB (fromIntegral . fst) ((/ 2) . fromIntegral . snd) (const 0.25)
                img = I.generateImage 2 3 fs :: I.ImageOfMatrix RGB Double
                ycc = I.mapPixel rgbToYCbCr img
                mono = I.mapPixel rgbToGray img
            forM_ [(I.height ycc, I.width ycc), (I.height mono, I.width mono)] $ \dims ->
                unless (dims == (2, 3)) (fail ("wrong dimensions: " ++ show dims))
            forM_ [(i, j) | i <- [0, 1], j <- [0, 1, 2]] $ \pos ->
                case (I.pixelAt ycc pos, I.pixelAt mono pos) of
                    (Just pixel, Just (Gray value)) -> check (show pos) [luma pixel] [value]
                    _ -> fail ("missing pixel at " ++ show pos)
        )
    ]
