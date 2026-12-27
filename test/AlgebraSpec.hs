module AlgebraSpec (tests) where

import Algebra.Matrix (frobenius, frobeniusWith)
import Algebra.Vector (dot, dotWith)
import Control.Monad (forM_, unless)
import qualified Data.Matrix as M
import qualified Data.Vector.Unboxed as V

expect :: (Eq a, Show a) => a -> a -> IO ()
expect wanted actual =
    unless (wanted == actual) (fail ("expected " ++ show wanted ++ ", got " ++ show actual))

tests :: [(String, IO ())]
tests = vectorTests ++ matrixTests

vectorTests :: [(String, IO ())]
vectorTests =
    [
        ( "dot / signed values and slices"
        , do
            let v = V.fromList [100, 1, -2, 3, 200 :: Int]
            expect (Just 12) (dot (V.slice 1 3 v) (V.fromList [4, 5, 6]))
        )
    ,
        ( "dot / rejects unequal lengths in both orders"
        , do
            let x = V.fromList [1, 2 :: Double]
            expect Nothing (dot x (V.take 1 x))
            expect Nothing (dot (V.take 1 x) x)
        )
    ,
        ( "dot and dotWith / empty input never samples"
        , do
            let empty = V.empty :: V.Vector Int
            expect (Just 0) (dot empty empty)
            expect 0 (dotWith empty (error "sampled empty vector"))
        )
    ,
        ( "dotWith / second vector supplied by logical index"
        , do
            let x = V.fromList [0.5, -1, 2 :: Double]
                y = V.fromList [1, 4, 9]
            expect 14.5 (dotWith x (y V.!))
            expect (dot x y) (Just (dotWith x (y V.!)))
        )
    ]

grid :: Int -> Int -> M.Matrix Int
grid h w = M.generate h w (\(M.PixelPos (i, j)) -> i * w + j + 1)

matrixTests :: [(String, IO ())]
matrixTests =
    [
        ( "frobenius / sums signed entrywise products"
        , do
            let a = grid 2 3
            expect (Just 91) (frobenius a a)
            expect (Just (-91)) (frobenius a (M.mapMatrix negate a))
        )
    ,
        ( "frobenius / equal area does not imply equal shape"
        , do
            expect Nothing (frobenius (grid 2 3) (grid 3 2))
            expect Nothing (frobenius (grid 0 3) (grid 0 4))
        )
    ,
        ( "frobeniusWith / empty axes never sample"
        , do
            forM_ [(0, 0), (0, 7), (5, 0)] $ \(h, w) -> do
                let a = grid h w
                expect (Just 0) (frobenius a a)
                expect 0 (frobeniusWith a (error "sampled empty matrix"))
        )
    ,
        ( "frobenius / independent origins and strides"
        , do
            let crop i j h w =
                    maybe (fail "invalid crop") pure
                        . M.subMatrix (M.PixelPos (i, j)) (M.Shape (h, w))
            a <- crop 1 1 2 3 (grid 4 5)
            b <- M.transpose <$> crop 0 2 3 2 (grid 3 4)
            -- a = [[7,8,9],[12,13,14]], b = [[3,7,11],[4,8,12]]
            expect (Just 496) (frobenius a b)
            expect (Just 496) (frobenius b a)
        )
    ,
        ( "frobeniusWith / coordinates are local to the transposed crop"
        , do
            let view = M.transpose (grid 4 5)
            a <- maybe (fail "invalid crop") pure (M.subMatrix (M.PixelPos (1, 1)) (M.Shape (3, 2)) view)
            let weight (M.PixelPos (i, j)) = 10 * i + j
            -- [[7,12],[8,13],[9,14]] against [[0,1],[10,11],[20,21]].
            expect 709 (frobeniusWith a weight)
            expect (frobenius a (M.generate 3 2 weight)) (Just (frobeniusWith a weight))
        )
    ,
        ( "frobeniusWith / matches the vector dot product in row-major order"
        , do
            let x = M.transpose (grid 4 3)
                y = M.mapMatrix (subtract 5) (grid 3 4)
                flat = V.fromList . M.toList
            expect (dot (flat x) (flat y)) (Just (frobeniusWith x (M.unsafeAt y)))
        )
    ]
