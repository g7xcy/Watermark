module TransformSpec (oneD, twoD) where

import Control.Monad (forM_, unless)
import qualified Data.Matrix as M
import qualified Data.Vector.Unboxed as V
import Signal.Transform.DCT (dct, idct)
import Signal.Transform.DCT2D (dct2, idct2)

-- Check length before zipping. The positive comparison also rejects NaN.
close :: [Double] -> [Double] -> IO ()
close expected actual = do
    unless (length expected == length actual) (fail "wrong coefficient count")
    forM_ (zip3 [0 :: Int ..] expected actual) $ \(i, x, y) ->
        unless (abs (x - y) <= 1e-10 * max 1 (abs x)) $
            fail ("index " ++ show i ++ ": expected " ++ show x ++ ", got " ++ show y)

-- Fixed references for the forward and inverse directions separately.
ramp :: V.Vector Double
ramp = V.fromList [1, 2, 3, 4]

spectrum :: V.Vector Double
spectrum = V.fromList [5, -2.230442497387663, 0, -0.1585126677811072]

oneD :: [(String, IO ())]
oneD =
    [ ("dct / four-point reference", close (V.toList spectrum) (V.toList (dct ramp)))
    , ("idct / four-point reference", close (V.toList ramp) (V.toList (idct spectrum)))
    , ("dct / odd-length impulse", close [1 / sqrt 3, 1 / sqrt 2, 1 / sqrt 6] (V.toList (dct (V.fromList [1, 0, 0]))))
    , ("dct / constant signal has only DC", close (3 * sqrt 8 : replicate 7 0) (V.toList (dct (V.replicate 8 3))))
    ,
        ( "dct and idct / empty and singleton"
        , forM_ [dct, idct] $ \f -> do
            close [] (V.toList (f V.empty))
            close [-3.75] (V.toList (f (V.singleton (-3.75))))
        )
    ,
        ( "dct / energy is preserved"
        , do
            let signal = V.fromList [-0.75, 2, 1, 0.81, -9, 0, 1.5]
                energy x = V.sum (V.map (\a -> a * a) x)
            close [energy signal] [energy (dct signal)]
        )
    ,
        ( "dct and idct / both round trips across even and odd lengths"
        , forM_ [2, 3, 5, 8, 17, 128] $ \n -> do
            let xs = V.generate n (\i -> sin (fromIntegral i) - 0.25)
            close (V.toList xs) (V.toList (idct (dct xs)))
            close (V.toList xs) (V.toList (dct (idct xs)))
        )
    ]

matrix :: Int -> Int -> [Double] -> M.Matrix Double
matrix h w xs = maybe (error "invalid reference matrix") id (M.fromList h w xs)

checkMatrix :: M.Matrix Double -> M.Matrix Double -> IO ()
checkMatrix want got = do
    unless (M.shape want == M.shape got) $
        fail ("expected " ++ show (M.shape want) ++ ", got " ++ show (M.shape got))
    close (M.toList want) (M.toList got)

-- A single sample at (1,2) excites both axes and the mixed frequencies.
impulse, coefficients :: M.Matrix Double
impulse = matrix 2 3 [0, 0, 0, 0, 0, 1]
coefficients = matrix 2 3 [1 / sqrt 6, -0.5, 1 / sqrt 12, -1 / sqrt 6, 0.5, -1 / sqrt 12]

twoD :: [(String, IO ())]
twoD =
    [ ("dct2 / rectangular impulse fixes sign and axis order", checkMatrix coefficients (dct2 impulse))
    , ("idct2 / rectangular inverse from fixed coefficients", checkMatrix impulse (idct2 coefficients))
    , ("dct2 / constant 8x8 block", checkMatrix (matrix 8 8 (4 : replicate 63 0)) (dct2 (matrix 8 8 (replicate 64 0.5))))
    ,
        ( "dct2 and idct2 / empty axes"
        , forM_ [(0, 0), (0, 3), (4, 0)] $ \(h, w) -> do
            let x = matrix h w []
            checkMatrix x (dct2 x)
            checkMatrix x (idct2 x)
        )
    ,
        ( "dct2 / one row and one column"
        , forM_ [(1, 4), (4, 1)] $ \(h, w) ->
            checkMatrix (matrix h w (V.toList spectrum)) (dct2 (matrix h w (V.toList ramp)))
        )
    ,
        ( "dct2 / transposed crop uses logical pixels"
        , do
            let grid = M.generate 5 4 (\(M.PixelPos (i, j)) -> if (i, j) == (3, 2) then 1 else 0)
            view <- maybe (fail "bad crop") pure (M.subMatrix (M.PixelPos (1, 1)) (M.Shape (2, 3)) (M.transpose grid))
            checkMatrix coefficients (dct2 view)
        )
    ,
        ( "dct2 and idct2 / round trips preserve shape and signed values"
        , forM_ [(1, 1), (3, 5), (8, 8), (7, 2)] $ \(h, w) -> do
            let x = M.generate h w (\(M.PixelPos (i, j)) -> fromIntegral (i * i - 3 * j) + 0.125)
            checkMatrix x (idct2 (dct2 x))
            checkMatrix x (dct2 (idct2 x))
        )
    ]
