module Watermark.Support (Test, expect, near, require, step, config, plane, samePlane) where

import Control.Monad (forM_, unless)
import Data.BlockView (BlockSize (..))
import qualified Data.Matrix as M
import Signal.Transform.Coefficient (Frequency (..))
import Watermark.Block (BlockConfig, mkBlockConfig)
import Watermark.QIM (Step, mkStep)

type Test = (String, IO ())

expect :: (Eq a, Show a) => a -> a -> IO ()
expect wanted actual =
    unless (wanted == actual) (fail ("expected " ++ show wanted ++ ", got " ++ show actual))

near :: String -> Double -> Double -> IO ()
near label wanted actual =
    unless (abs (wanted - actual) <= 1e-10 * max 1 (abs wanted)) $
        fail (label ++ ": expected " ++ show wanted ++ ", got " ++ show actual)

require :: String -> Maybe a -> IO a
require message = maybe (fail message) pure

step :: Double -> IO Step
step d = require ("rejected step " ++ show d) (mkStep d)

config :: Double -> (Int, Int) -> IO BlockConfig
config d uv = do
    s <- step d
    require ("rejected frequency " ++ show uv) (mkBlockConfig (BlockSize 8 8) s (Frequency uv))

-- A non-symmetric signal with energy on both axes.
plane :: Int -> Int -> M.Matrix Double
plane h w = M.generate h w $ \(M.PixelPos (i, j)) ->
    0.45 + 0.21 * cos (fromIntegral (3 * i + j * j)) + 0.08 * sin (fromIntegral (i * j - j))

samePlane :: M.Matrix Double -> M.Matrix Double -> IO ()
samePlane wanted actual = do
    expect (M.shape wanted) (M.shape actual)
    forM_ [0 .. M.rows wanted - 1] $ \i ->
        forM_ [0 .. M.cols wanted - 1] $ \j -> do
            let p = M.PixelPos (i, j)
            near (show p) (M.unsafeAt wanted p) (M.unsafeAt actual p)
