module Main (main) where

import qualified AlgebraSpec
import qualified AlphaSpec
import qualified BlockViewSpec
import qualified CacheSpec
import qualified CoefficientSpec
import qualified ColorSpaceSpec
import qualified CommandSpec as CLI
import Control.Exception (ErrorCall, SomeException, displayException, evaluate, try)
import Control.Monad (forM, forM_, unless, when)
import qualified Data.Matrix as M
import Data.List (isInfixOf)
import Data.Maybe (isNothing)
import qualified Data.Vector.Unboxed as V
import Data.Word (Word8)
import qualified ImageBlockSpec
import qualified ImageIOSpec
import qualified ImageSpec
import qualified JuicyPixelsSpec
import qualified QuantizationSpec
import qualified RGBASpec
import qualified RoundTripSpec
import System.Environment (getArgs)
import System.Exit (exitFailure)
import qualified TransformSpec
import qualified Watermark.BlockSpec as WB
import qualified Watermark.FillSpec as Fill
import qualified Watermark.PayloadSpec as Payload
import qualified Watermark.PipelineSpec as Pipeline
import qualified Watermark.PlanSpec as PlanSpec
import qualified Watermark.PngSpec as WP
import qualified Watermark.QIMSpec as WQ
import qualified Watermark.RedundancySpec as WR

-- Tests use only the public API. No Eq or Show instance is required for Matrix.
type Test = (String, IO ())

expect :: (Eq a, Show a) => a -> a -> IO ()
expect expected actual =
    unless (expected == actual) $
        fail ("expected " ++ show expected ++ ", got " ++ show actual)

withMatrix :: Int -> Int -> [Int] -> (M.Matrix Int -> IO ()) -> IO ()
withMatrix h w xs check =
    case M.fromList h w xs of
        Nothing -> fail ("fromList rejected shape " ++ show (h, w))
        Just m -> check m

shape :: M.Matrix a -> (Int, Int)
shape m = (M.rows m, M.cols m)

core :: [Test]
core =
    [
        ( "fromList / preserves 2x3 shape and row order"
        , withMatrix 2 3 [1 .. 6] $ \m -> do
            expect (2, 3) (shape m)
            expect [1 .. 6] (M.toList m)
        )
    ,
        ( "fromList / rejects too few elements"
        , expect True (isNothing (M.fromList 2 3 [1 .. 5 :: Int]))
        )
    ,
        ( "fromList / rejects too many elements"
        , expect True (isNothing (M.fromList 2 3 [1 .. 7 :: Int]))
        )
    ,
        ( "fromList / rejects negative dimensions even if product is positive"
        , expect True (isNothing (M.fromList (-2) (-3) [1 .. 6 :: Int]))
        )
    ,
        ( "fromList / rejects size overflow before allocation"
        , expect True (isNothing (M.fromList maxBound maxBound [1 :: Int]))
        )
    ,
        ( "fromList / empty shapes keep both dimensions"
        , forM_ [(0, 0), (0, 3), (2, 0)] $ \(h, w) ->
            withMatrix h w [] $ \m -> do
                expect (h, w) (shape m)
                expect [] (M.toList m)
                expect Nothing (M.at m (M.PixelPos (0, 0)))
        )
    ,
        ( "at / zero-based (row, col), including row transitions"
        , withMatrix 2 3 [1 .. 6] $ \m ->
            expect
                (map Just [1 .. 6])
                (map (M.at m . M.PixelPos) [(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2)])
        )
    ,
        ( "at / invalid column cannot wrap into an adjacent row"
        , withMatrix 2 3 [1 .. 6] $ \m -> do
            expect Nothing (M.at m (M.PixelPos (0, 3)))
            expect Nothing (M.at m (M.PixelPos (1, -1)))
        )
    ,
        ( "at / invalid rows and extreme coordinates"
        , withMatrix 2 3 [1 .. 6] $ \m ->
            forM_ [(-1, 0), (2, 0), (maxBound, 0), (0, minBound)] $ expect Nothing . M.at m . M.PixelPos
        )
    ,
        ( "generate / non-square coordinate order"
        , let m = M.generate 2 3 (\(M.PixelPos (r, c)) -> 10 * r + c)
           in do
                expect (2, 3) (shape m)
                expect [0, 1, 2, 10, 11, 12] (M.toList m)
        )
    ,
        ( "generate / singleton, row and column shapes"
        , forM_ [(1, 1), (1, 5), (5, 1)] $ \(h, w) -> do
            let m = M.generate h w (\(M.PixelPos (i, j)) -> i + j)
            expect (h, w) (shape m)
            expect [0 .. max h w - 1] (M.toList m)
        )
    ]

mapping :: [Test]
mapping =
    [
        ( "mapMatrix / Word8 to Double preserves shape and values"
        , let pixels = M.generate 2 2 (\(M.PixelPos (r, c)) -> [0, 64, 128, 255 :: Word8] !! (2 * r + c))
              m = M.mapMatrix (fromIntegral :: Word8 -> Double) pixels
           in do
                expect (2, 2) (shape m)
                expect [0, 64, 128, 255] (M.toList m)
        )
    ,
        ( "mapMatrix / identity and composition"
        , withMatrix 2 3 [1 .. 6] $ \m -> do
            expect [1 .. 6] (M.toList (M.mapMatrix id m))
            let twice = M.mapMatrix (* 2) (M.mapMatrix (+ 1) m)
            expect [4, 6, 8, 10, 12, 14] (M.toList twice)
            expect (M.toList twice) (M.toList (M.mapMatrix ((* 2) . (+ 1)) m))
        )
    ]

geometry :: [Test]
geometry =
    [
        ( "transpose / shape and row order"
        , withMatrix 2 3 [1 .. 6] $ \m -> do
            let t = M.transpose m
            expect (3, 2) (shape t)
            expect [1, 4, 2, 5, 3, 6] (M.toList t)
        )
    ,
        ( "transpose / two transposes recover the input"
        , withMatrix 2 3 [1 .. 6] $ \m -> do
            let t = M.transpose (M.transpose m)
            expect (2, 3) (shape t)
            expect [1 .. 6] (M.toList t)
        )
    ]

-- Distinct values in every cell of the grids below, independent of storage order.
cell :: M.PixelPos -> Int
cell (M.PixelPos (r, c)) = 100 * r + c + 1

coords :: (Int, Int) -> [(Int, Int)]
coords (h, w) = [(i, j) | i <- [0 .. h - 1], j <- [0 .. w - 1]]

forShapes :: (Int -> Int -> IO ()) -> IO ()
forShapes check =
    forM_ [(h, w) | h <- [0 .. 32], w <- [0 .. 32]] $ uncurry check

-- Use the expected dimensions, so an incorrect shape cannot skip assertions.
checkCells :: (Int, Int) -> ((Int, Int) -> Int) -> M.Matrix Int -> IO ()
checkCells dims value m = do
    expect dims (shape m)
    forM_ (coords dims) $ \p -> do
        let wanted = Just (value p)
            actual = M.at m (M.PixelPos p)
        unless (wanted == actual) $
            fail (show dims ++ " at " ++ show p ++ ": expected " ++ show wanted ++ ", got " ++ show actual)

expectLengthError :: String -> M.Matrix Int -> IO ()
expectLengthError message m = do
    result <- try (evaluate m) :: IO (Either ErrorCall (M.Matrix Int))
    case result of
        Left err | message `isInfixOf` displayException err -> pure ()
        Left err -> fail (displayException err)
        Right resultMatrix -> fail ("accepted invalid length for " ++ show (M.shape resultMatrix))

views :: [Test]
views =
    [
        ( "mapRows and mapCols / reverse logical axes of a transposed crop"
        , do
            let src = M.generate 4 5 (\(M.PixelPos (i, j)) -> 10 * i + j)
            cropped <- maybe (fail "invalid crop") pure (M.subMatrix (M.PixelPos (1, 1)) (M.Shape (2, 3)) src)
            let m = M.transpose cropped
            checkCells (3, 2) (\(i, j) -> 10 * (j + 1) + 3 - i) (M.mapCols V.reverse m)
            checkCells (3, 2) (\(i, j) -> 10 * (2 - j) + 1 + i) (M.mapRows V.reverse m)
        )
    ,
        ( "mapRows and mapCols / empty axes preserve shape without sampling"
        , forM_ [(0, 0), (0, 4), (3, 0)] $ \(h, w) ->
            withMatrix h w [] $ \m -> do
                let unused :: V.Vector Int -> V.Vector Bool
                    unused = error "unexpected callback"
                expect (h, w) (shape (M.mapRows unused m))
                expect (h, w) (shape (M.mapCols unused m))
        )
    ,
        ( "mapRows / uneven lengths cannot cancel across rows"
        , withMatrix 2 2 [1 .. 4] $ \m -> do
            let change v = if V.head v == 1 then V.tail v else V.cons 0 v
            expectLengthError "mapRows: expected length 2, got 1" (M.mapRows change m)
        )
    ,
        ( "mapCols / reject a longer column"
        , withMatrix 2 3 [1 .. 6] $ \m ->
            expectLengthError "mapCols: expected length 2, got 3" (M.mapCols (V.cons 0) m)
        )
    ,
        ( "fromList / every coordinate on grids up to 32x32"
        , forShapes $ \h w ->
            withMatrix h w (map (cell . M.PixelPos) (coords (h, w))) $
                checkCells (h, w) (cell . M.PixelPos)
        )
    ,
        ( "generate / every coordinate on grids up to 32x32"
        , forShapes $ \h w ->
            checkCells (h, w) (cell . M.PixelPos) (M.generate h w cell)
        )
    ,
        ( "unsafeAt / agrees with at on every valid coordinate up to 32x32"
        , forShapes $ \h w -> do
            let m = M.generate h w cell
            forM_ (coords (h, w)) $ \pos -> do
                expect (M.at m (M.PixelPos pos)) (Just (M.unsafeAt m (M.PixelPos pos)))
                let (i, j) = pos
                expect (cell (M.PixelPos pos)) (M.unsafeAt (M.transpose m) (M.PixelPos (j, i)))
        )
    ,
        ( "transpose / at exchanges coordinates"
        , forShapes $ \h w ->
            checkCells (w, h) (\(i, j) -> cell (M.PixelPos (j, i))) (M.transpose (M.generate h w cell))
        )
    ,
        ( "transpose / two transposes restore every coordinate independently of toList"
        , forShapes $ \h w ->
            checkCells (h, w) (cell . M.PixelPos) (M.transpose (M.transpose (M.generate h w cell)))
        )
    ,
        ( "transpose / bounds follow the view, including empty shapes"
        , forShapes $ \h w -> do
            let t = M.transpose (M.generate h w cell)
            expect (w, h) (shape t)
            forM_ [(-1, 0), (0, -1), (w, 0), (0, h), (maxBound, 0), (0, maxBound)] $ expect Nothing . M.at t . M.PixelPos
            when (h == 0 || w == 0) $ do
                expect [] (M.toList t)
                expect Nothing (M.at t (M.PixelPos (0, 0)))
        )
    ,
        ( "toList / logical row order agrees with at after transpose"
        , withMatrix 2 3 [10, 20, 30, 40, 50, 60] $ \m -> do
            let t = M.transpose m
                wanted = [10, 40, 20, 50, 30, 60]
                observed = map (M.at t . M.PixelPos) (coords (3, 2))
            expect (map Just wanted) observed
            expect wanted (M.toList t)
        )
    ,
        ( "mapMatrix / commutes with transpose at every coordinate"
        , forShapes $ \h w -> do
            let m = M.generate h w cell
                f x = 3 * x - 7
                value (i, j) = f (cell (M.PixelPos (j, i)))
            checkCells (w, h) value (M.mapMatrix f (M.transpose m))
            checkCells (w, h) value (M.transpose (M.mapMatrix f m))
        )
    ,
        ( "mapMatrix / type-changing map keeps transposed pixel order"
        , let pixels = M.generate 2 3 (\(M.PixelPos (i, j)) -> fromIntegral (10 * i + j) :: Word8)
              mapped = M.mapMatrix (fromIntegral :: Word8 -> Double) (M.transpose pixels)
              wanted = [0, 10, 1, 11, 2, 12]
           in do
                expect (3, 2) (shape mapped)
                expect (map Just wanted) (map (M.at mapped . M.PixelPos) (coords (3, 2)))
                expect wanted (M.toList mapped)
        )
    ]

-- subMatrix (PixelPos (row, col)) (Shape (height, width)) source, with zero-based positions.
crops :: [Test]
crops =
    [
        ( "subMatrix / nested crop of a transposed view"
        , let m = M.generate 5 7 cell
              nested =
                M.subMatrix (M.PixelPos (1, 1)) (M.Shape (5, 4)) (M.transpose m)
                    >>= M.subMatrix (M.PixelPos (2, 1)) (M.Shape (3, 2))
           in case nested of
                Nothing -> fail "valid nested crop rejected"
                Just s -> do
                    checkCells (3, 2) (\(i, j) -> cell (M.PixelPos (2 + j, 3 + i))) s
                    expect [204, 304, 205, 305, 206, 306] (M.toList s)
                    forM_ (coords (3, 2)) $ \(i, j) ->
                        expect (cell (M.PixelPos (2 + j, 3 + i))) (M.unsafeAt s (M.PixelPos (i, j)))
                    expect Nothing (M.at s (M.PixelPos (0, 2)))
        )
    ,
        ( "subMatrix / transpose keeps the offset and the original row stride"
        , withMatrix 4 5 [1 .. 20] $ \m ->
            case M.subMatrix (M.PixelPos (1, 1)) (M.Shape (2, 3)) m of
                Nothing -> fail "valid crop rejected"
                Just s -> do
                    let t = M.transpose s
                    expect (M.Shape (3, 2)) (M.shape t)
                    expect [7, 12, 8, 13, 9, 14] (M.toList t)
                    expect (Just 14) (M.at t (M.PixelPos (2, 1)))
        )
    ,
        ( "mapMatrix / never evaluates pixels outside the cropped view"
        , let m = M.generate 4 5 cell
              convert x
                | x `elem` [102, 103, 202, 203] = fromIntegral x :: Double
                | otherwise = error ("mapped a hidden pixel: " ++ show x)
           in case M.subMatrix (M.PixelPos (1, 1)) (M.Shape (2, 2)) m of
                Nothing -> fail "valid crop rejected"
                Just s -> do
                    let t = M.mapMatrix convert (M.transpose s)
                    expect (M.Shape (2, 2)) (M.shape t)
                    expect [102, 202, 103, 203] (M.toList t)
                    expect (Just 203) (M.at t (M.PixelPos (1, 1)))
        )
    ,
        ( "subMatrix / non-square interior crop skips the row padding"
        , withMatrix 4 5 [1 .. 20] $ \m ->
            case M.subMatrix (M.PixelPos (1, 1)) (M.Shape (2, 3)) m of
                Nothing -> fail "valid interior crop rejected"
                Just s -> do
                    expect (2, 3) (shape s)
                    expect [7, 8, 9, 12, 13, 14] (M.toList s)
        )
    ,
        ( "subMatrix / reaches the bottom and right edges exactly"
        , withMatrix 3 4 [1 .. 12] $ \m ->
            expect (Just [7, 8, 11, 12]) (M.toList <$> M.subMatrix (M.PixelPos (1, 2)) (M.Shape (2, 2)) m)
        )
    ,
        ( "subMatrix / full matrix and last pixel"
        , withMatrix 2 3 [1 .. 6] $ \m -> do
            expect (Just [1 .. 6]) (M.toList <$> M.subMatrix (M.PixelPos (0, 0)) (M.Shape (2, 3)) m)
            expect (Just [6]) (M.toList <$> M.subMatrix (M.PixelPos (1, 2)) (M.Shape (1, 1)) m)
        )
    ,
        ( "subMatrix / refuses out-of-range rectangles"
        , withMatrix 2 3 [1 .. 6] $ \m ->
            forM_
                [ ((-1, 0), (1, 1))
                , ((0, -1), (1, 1))
                , ((0, 0), (-1, 2))
                , ((1, 0), (2, 1))
                , ((0, 2), (1, 2))
                , ((1, 1), (maxBound, 1))
                ]
                $ \(origin, size) ->
                    unless (isNothing (M.subMatrix (M.PixelPos origin) (M.Shape size) m)) $
                        fail ("unexpected crop " ++ show (origin, size))
        )
    ,
        ( "subMatrix / extract an 8x8 block from a 16x16 plane"
        , let m = M.generate 16 16 (\(M.PixelPos (r, c)) -> 16 * r + c)
           in case M.subMatrix (M.PixelPos (8, 8)) (M.Shape (8, 8)) m of
                Nothing -> fail "valid DCT block rejected"
                Just s -> do
                    expect (8, 8) (shape s)
                    expect [16 * r + c | r <- [8 .. 15], c <- [8 .. 15]] (M.toList s)
        )
    ]

main :: IO ()
main = do
    args <- getArgs
    let withoutCrops = core ++ mapping ++ geometry ++ views ++ ImageSpec.tests
        blocks = BlockViewSpec.tests ++ ImageBlockSpec.tests
        baseline = withoutCrops ++ crops ++ JuicyPixelsSpec.tests ++ ImageIOSpec.tests ++ ColorSpaceSpec.tests ++ blocks ++ CacheSpec.tests
        exercises =
            [ ("--alpha", AlphaSpec.tests)
            , ("--rgba-codec", RGBASpec.codecTests)
            , ("--rgba-io", RGBASpec.ioTests)
            , ("--quantization", QuantizationSpec.tests)
            , ("--dct", TransformSpec.oneD)
            , ("--dct2", TransformSpec.twoD)
            , ("--roundtrip", RoundTripSpec.tests)
            ]
        next = concatMap snd exercises
        previous = baseline ++ next
        setup = CoefficientSpec.setup ++ WQ.setup ++ WB.setup ++ WP.setup ++ PlanSpec.tests
        coefficients = CoefficientSpec.readTests ++ CoefficientSpec.editTests
        qim = WQ.embedTests ++ WQ.extractTests ++ WQ.laws
        redundancy = WR.majorityTests ++ WR.encodeTests ++ WR.decodeTests ++ WR.laws
        watermark =
            setup ++ coefficients ++ qim ++ WB.tests ++ WP.tests
                ++ redundancy ++ Payload.tests ++ Fill.tests
        completed = previous ++ AlgebraSpec.tests ++ setup ++ qim ++ CoefficientSpec.readTests
        groups =
            [ ("--algebra", AlgebraSpec.tests)
            , ("--previous", previous)
            , ("--wm-setup", setup)
            , ("--plan", PlanSpec.tests)
            , ("--read-coeff", CoefficientSpec.readTests)
            , ("--edit-coeff", CoefficientSpec.editTests)
            , ("--coefficient", coefficients)
            , ("--embed-bit", WQ.embedTests)
            , ("--extract-bit", WQ.extractTests)
            , ("--qim", qim)
            , ("--majority", WR.majorityTests)
            , ("--encode-repeated", WR.encodeTests)
            , ("--decode-repeated", WR.decodeTests)
            , ("--redundancy", redundancy)
            , ("--bytes-to-bits", Payload.bytesToBitsTests)
            , ("--bits-to-bytes", Payload.bitsToBytesTests)
            , ("--encode-text", Payload.encodeTests)
            , ("--decode-text", Payload.decodeTests)
            , ("--payload-e2e", Payload.endToEnd)
            , ("--payload", Payload.tests)
            , ("--plan-fill", Fill.planTests)
            , ("--encode-filled", Fill.encodeTests)
            , ("--decode-filled", Fill.decodeTests)
            , ("--fill-laws", Fill.laws)
            , ("--fill-e2e", Fill.endToEnd)
            , ("--fill", Fill.tests)
            , ("--cli-options", CLI.optionTests)
            , ("--cli-syntax", CLI.syntaxTests)
            , ("--cli-semantics", CLI.semanticTests)
            , ("--cli-args", CLI.argumentTests)
            , ("--cli-line", CLI.lineTests)
            , ("--cli-frontend", CLI.frontendTests)
            , ("--cli-plan", CLI.planTests)
            , ("--cli-format", CLI.formatTests)
            , ("--cli-image", CLI.imageTests)
            , ("--cli-embed", CLI.embedTests)
            , ("--cli-extract", CLI.extractTests)
            , ("--cli-verify", CLI.verifyTests)
            , ("--cli-e2e", CLI.processTests)
            , ("--cli", CLI.tests)
            , ("--wm-block", WB.tests)
            , ("--wm-png", WP.tests)
            , ("--watermark", watermark)
            , ("--regression", Pipeline.regression)
            , ("--e2e", Pipeline.endToEnd)
            , ("--distortion", Pipeline.distortion)
            , ("--all", previous ++ AlgebraSpec.tests ++ watermark ++ Pipeline.regression ++ Pipeline.endToEnd ++ Pipeline.distortion ++ CLI.tests)
            ] ++ exercises
    tests <- case args of
        [] -> do
            putStrLn "Use --test-options=--all to include coefficient editing, block, PNG, redundancy, payload, fill and CLI exercises."
            pure completed
        ["--baseline"] -> pure baseline
        ["--next"] -> pure next
        [flag] | Just group <- lookup flag groups -> pure group
        ["--no-crops"] -> pure withoutCrops
        ["--views"] -> pure views
        ["--image"] -> pure ImageSpec.tests
        ["--codec"] -> pure JuicyPixelsSpec.tests
        ["--io"] -> pure ImageIOSpec.tests
        ["--color"] -> pure ColorSpaceSpec.tests
        ["--blocks"] -> pure blocks
        ["--cache"] -> pure CacheSpec.tests
        _ -> fail ("Choose one of --no-crops --views --image --codec --io --color --blocks --cache --baseline --next " ++ unwords (map fst groups))
    results <- forM tests $ \(name, action) -> do
        result <- try action :: IO (Either SomeException ())
        case result of
            Right () -> putStrLn ("PASS  " ++ name) >> pure True
            Left err -> do
                putStrLn ("FAIL  " ++ name ++ "\n      " ++ displayException err)
                pure False
    let passed = length (filter id results)
    putStrLn (show passed ++ "/" ++ show (length tests) ++ " passed")
    unless (and results) exitFailure
