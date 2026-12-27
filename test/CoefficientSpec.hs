module CoefficientSpec (setup, readTests, editTests) where

import Control.Monad (forM_)
import qualified Data.Matrix as M
import Data.Maybe (isNothing)
import Signal.Transform.Coefficient
import Signal.Transform.DCT2D (dct2, idct2)
import Watermark.Support

setup :: [Test]
setup =
    [
        ( "Frequency / zero-based vertical and horizontal bounds"
        , do
            let valid = inBounds (M.Shape (2, 5)) . Frequency
            mapM_ (expect True . valid) [(0, 0), (1, 4)]
            mapM_ (expect False . valid) [(-1, 0), (0, -1), (2, 0), (0, 5), (maxBound, minBound)]
            forM_ [(0, 0), (0, 5), (2, 0), (-1, 3)] $ \hw ->
                expect False (inBounds (M.Shape hw) (Frequency (0, 0)))
        )
    ]

view :: IO (M.Matrix Double)
view =
    require "invalid test crop" $
        M.subMatrix (M.PixelPos (2, 1)) (M.Shape (3, 5)) (M.transpose (plane 7 6))

invalid :: (Frequency -> M.Matrix Double -> IO ()) -> IO ()
invalid run =
    forM_ [(0, 0), (0, 5), (2, 0), (2, 5)] $ \(h, w) ->
        forM_ [(-1, 0), (0, -1), (h, 0), (0, w), (maxBound, 0), (0, minBound)] $ \uv ->
            run (Frequency uv) (plane h w)

checkAll :: M.Matrix Double -> IO ()
checkAll x = do
    let spectrum = dct2 x
    forM_ [(u, v) | u <- [0 .. M.rows x - 1], v <- [0 .. M.cols x - 1]] $ \uv -> do
        let f = Frequency uv
        actual <- require ("missing " ++ show f) (coefficientAt f x)
        near (show (M.shape x, f)) (M.unsafeAt spectrum (M.PixelPos uv)) actual

readTests :: [Test]
readTests =
    [
        ( "coefficientAt / 8x8 constant gives DC 4 and no AC"
        , do
            let x = M.generate 8 8 (const 0.5)
            forM_ [((0, 0), 4), ((0, 3), 0), ((2, 0), 0), ((2, 3), 0)] $ \(uv, want) ->
                require "missing coefficient" (coefficientAt (Frequency uv) x) >>= near (show uv) want
        )
    ,
        ( "coefficientAt / rectangular impulse fixes sign and axis order"
        , do
            let x = M.generate 2 3 (\(M.PixelPos p) -> if p == (1, 2) then 1 else 0)
            forM_ [((0, 1), -0.5), ((1, 0), -(1 / sqrt 6)), ((1, 2), -(1 / sqrt 12))] $ \(uv, want) ->
                require "missing coefficient" (coefficientAt (Frequency uv) x) >>= near (show uv) want
        )
    ,
        ( "coefficientAt / every coordinate agrees with dct2"
        , mapM_ (checkAll . uncurry plane) [(1, 1), (1, 7), (4, 1), (3, 5), (8, 8)]
        )
    , ("coefficientAt / logical axes of a transposed crop", view >>= checkAll)
    ,
        ( "coefficientAt / invalid coordinates and empty axes"
        , invalid (\f x -> expect Nothing (coefficientAt f x))
        )
    ]

-- Construct the entire edited spectrum independently of the new API.
checkEdit :: M.Matrix Double -> (Int, Int) -> (Double -> Double) -> IO ()
checkEdit x uv f = do
    let spectrum = dct2 x
        target = M.generate (M.rows x) (M.cols x) $ \p ->
            let old = M.unsafeAt spectrum p
             in if p == M.PixelPos uv then f old else old
    out <- require ("rejected " ++ show uv) (modifyCoefficient (Frequency uv) f x)
    samePlane (idct2 target) out
    samePlane target (dct2 out)

editTests :: [Test]
editTests =
    [
        ( "modifyCoefficient / target versus increment, signed DC and no clipping"
        , do
            let x = M.generate 2 3 (const 0.5)
            forM_ [-2, 0, 3] $ \z -> checkEdit x (0, 0) (const (z * sqrt 6))
        )
    ,
        ( "modifyCoefficient / nonlinear edit changes only the requested frequency"
        , do
            x <- view
            forM_ [(0, 1), (1, 0), (2, 4)] $ \uv -> checkEdit x uv (\c -> c * c - 0.25)
        )
    ,
        ( "modifyCoefficient / identity and negation on singleton axes"
        , forM_ [(1, 1), (4, 1), (1, 7)] $ \(h, w) ->
            forM_ [id, negate] (checkEdit (plane h w) (h - 1, w - 1))
        )
    ,
        ( "modifyCoefficient / invalid coordinates do not demand the callback"
        , invalid (\f x -> expect True (isNothing (modifyCoefficient f (error "invalid edit evaluated") x)))
        )
    ]
