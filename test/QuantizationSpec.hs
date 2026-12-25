module QuantizationSpec (tests) where

import Control.Monad (forM_, unless)
import Image.Quantization

tests :: [(String, IO ())]
tests =
    [
        ( "normalize8 / all 256 levels are equally spaced"
        , forM_ [0 .. 255] $ \x -> do
            let y = normalize8 x
            unless (y >= 0 && y <= 1 && abs (255 * y - fromIntegral x) <= 1e-12) $
                fail ("unexpected level at " ++ show x ++ ": " ++ show y)
        )
    ,
        ( "quantize8 / exact endpoints and saturation"
        , check
            [(-1e100, 0), (-0.001, 0), (0, 0), (1, 255), (1.01, 255), (1e100, 255)]
        )
    ,
        ( "quantize8 / nearest byte with ties to even"
        , check
            [(0.5 / 255, 0), (1.5 / 255, 2), (2.5 / 255, 2), (2.51 / 255, 3), (0.5, 128), (254.5 / 255, 254)]
        )
    , ("quantize8 / nonfinite inputs", check [(0 / 0, 0), (-1 / 0, 0), (1 / 0, 255)])
    ,
        ( "quantization / every byte round trips exactly"
        , forM_ [0 .. 255] $ \x ->
            unless (quantize8 (normalize8 x) == x) (fail ("lost byte " ++ show x))
        )
    ]
  where
    check pairs = forM_ pairs $ \(x, want) ->
        unless (quantize8 x == want) (fail (show x ++ " should give " ++ show want))
