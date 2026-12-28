{- | Convert between byte samples and normalized floating-point samples.
These conversions apply to one channel at a time. Signed chroma differences
have a different range and must be converted back to RGB before quantization.
-}
module Image.Quantization (
    normalize8,
    quantize8,
) where

import Data.Word (Word8)

{- | Uniformly map the 256 byte values to @[0,1]@, including both endpoints.

> quantize8 (normalize8 x) == x
-}
normalize8 :: Word8 -> Double
normalize8 = (/ 255.0) . fromIntegral

{- | Saturate values outside @[0,1]@, then choose the nearest byte.
Halfway cases in the scaled value round to even, as with 'round'.
Negative infinity maps to 0, positive infinity to 255, and NaN to 0.
-}
quantize8 :: Double -> Word8
quantize8 =
    let
        saturate :: Double -> Double
        saturate x
            | x > 1 = 1
            | x < 0 = 0
            | isNaN x = 0
            | otherwise = x
     in
        round . (* 255.0) . saturate
