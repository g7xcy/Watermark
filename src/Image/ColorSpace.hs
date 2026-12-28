{- | Pixel conversions for use with 'Data.Image.mapPixel'.

Use the normalized signals from ITU-R BT.601 (before digital coding).
R', G', B' and luma Y' are nominally in [0, 1]. Cb and Cr are signed
differences in [-0.5, 0.5], with zero for neutral colours. Gray stores Y'.
These functions do not linearize, clip, round, or add a byte offset.
-}
module Image.ColorSpace (
    rgbToYCbCr,
    yCbCrToRGB,
    rgbToGray,
    grayToRGB,
) where

import Data.Color (Gray (..), RGB (..), YCbCr (..))

-- | Convert a nonlinear RGB sample to luma, blue difference and red difference.
rgbToYCbCr :: (Fractional a) => RGB a -> YCbCr a
rgbToYCbCr (RGB r g b) =
    let
        l = 0.299 * r + 0.587 * g + 0.114 * b
        cb = (b - l) / 1.772
        cr = (r - l) / 1.402
     in
        YCbCr l cb cr

-- | Recover RGB, preserving out-of-gamut values until the caller quantizes.
yCbCrToRGB :: (Fractional a) => YCbCr a -> RGB a
yCbCrToRGB (YCbCr y cb cr) =
    let
        r = y + 1.402 * cr
        g = (y - 0.299 * r - 0.114 * b) / 0.587
        b = y + 1.772 * cb
     in
        RGB r g b

-- | Keep the same luma as 'rgbToYCbCr'.
rgbToGray :: (Fractional a) => RGB a -> Gray a
rgbToGray (RGB r g b) = let l = 0.299 * r + 0.587 * g + 0.114 * b in Gray l

-- | Replicate one gray sample across all three channels.
grayToRGB :: Gray a -> RGB a
grayToRGB (Gray g) = RGB g g g
