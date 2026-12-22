module BlockViewSpec (tests) where

import Control.Monad (forM_, unless)
import Data.BlockView
import qualified Data.Matrix as M
import Data.Maybe (isNothing)

expect :: (Eq a, Show a) => a -> a -> IO ()
expect x y = unless (x == y) (fail ("expected " ++ show x ++ ", got " ++ show y))

require :: Either BlockError a -> IO a
require = either (fail . show) pure

at :: BlockView a -> BlockPos -> IO a
at v p = maybe (fail ("missing block at " ++ show p)) pure (blockAt v p)

cell :: PixelPos -> Int
cell (PixelPos (i, j)) = 100 * i + j

fixture :: IO (BlockView (M.Matrix Int))
fixture = require (splitBlocks (BlockSize 3 4) (M.generate 5 7 cell))

tests :: [(String, IO ())]
tests =
    [ ( "Matrix and BlockView share positions and shapes"
      , do
            let m = M.generate 5 7 cell
            v <- require (generateBlocks (BlockSize 3 4) (M.shape m) (,))
            (origin, extent) <- at v (BlockPos (1, 1))
            expect (Just 304) (M.at m origin)
            expect (Just extent) (M.shape <$> M.subMatrix origin extent m)
      )
    , ( "generateBlocks / pixel origins and partial edge extents"
      , do
            v <- require (generateBlocks (BlockSize 3 4) (Shape (5, 7)) (,))
            expect (Shape (5, 7)) (originalShape v)
            expect (BlockSize 3 4) (blockSize v)
            expect (GridShape (2, 2)) (gridShape v)
            expect
                [ (PixelPos (0, 0), Shape (3, 4))
                , (PixelPos (0, 4), Shape (3, 3))
                , (PixelPos (3, 0), Shape (2, 4))
                , (PixelPos (3, 4), Shape (2, 3))
                ]
                =<< mapM (at v . BlockPos) [(0, 0), (0, 1), (1, 0), (1, 1)]
      )
    , ( "generateBlocks / rejects invalid sizes, dimensions and area overflow"
      , do
            let build size dims = gridShape <$> generateBlocks size (Shape dims) (,)
            forM_ [BlockSize 0 1, BlockSize 2 0, BlockSize (-1) 2, BlockSize 3 (-4)] $ \size ->
                expect (Left (InvalidBlockSize size)) (build size (0, 0))
            forM_ [(-2, 2), (0, -1), (-1, -1)] $ \dims ->
                expect (Left (InvalidShape (Shape dims))) (build (BlockSize 1 1) dims)
            expect (Left SizeOverflow) (build (BlockSize 1 1) (maxBound, 2))
      )
    , ( "generateBlocks / ceiling division near maxBound never adds past Int"
      , do
            v <- require (generateBlocks (BlockSize 2 maxBound) (Shape (maxBound, 1)) (,))
            let lastRow = maxBound `div` 2
            expect (GridShape (lastRow + 1, 1)) (gridShape v)
            expect (PixelPos (maxBound - 1, 0), Shape (1, 1)) =<< at v (BlockPos (lastRow, 0))
      )
    , ( "blockAt / out-of-range keys never evaluate a block"
      , do
            v <- require (generateBlocks (BlockSize 2 3) (Shape (4, 9)) (\_ _ -> error "unexpected lookup" :: Int))
            expect (GridShape (2, 3)) (gridShape v)
            forM_ [(-1, 0), (1, -1), (0, 3), (2, 0), (maxBound, minBound)] $ \p ->
                expect True (isNothing (blockAt v (BlockPos p)))
      )
    , ( "splitBlocks / all edge blocks contain the expected pixels"
      , do
            v <- fixture
            expect [4, 5, 6, 104, 105, 106, 204, 205, 206] . M.toList =<< at v (BlockPos (0, 1))
            expect [300, 301, 302, 303, 400, 401, 402, 403] . M.toList =<< at v (BlockPos (1, 0))
            expect [304, 305, 306, 404, 405, 406] . M.toList =<< at v (BlockPos (1, 1))
      )
    , ( "splitBlocks / crop after transpose keeps logical offsets"
      , do
            let source = M.transpose (M.generate 6 8 cell)
            m <- maybe (fail "invalid crop") pure (M.subMatrix (M.PixelPos (1, 2)) (M.Shape (5, 3)) source)
            v <- require (splitBlocks (BlockSize 2 2) m)
            expect [403, 404] . M.toList =<< at v (BlockPos (1, 1))
            expect [405] . M.toList =<< at v (BlockPos (2, 1))
            expect (M.toList m) . M.toList =<< require (reassemble v)
      )
    , ( "BlockView / fmap changes the value type and only demands the requested block"
      , do
            v <- require (generateBlocks (BlockSize 1 1) (Shape (3, 4)) $ \p _ ->
                if p == PixelPos (1, 2) then 42 :: Int else error "forced a neighbour")
            let out = fmap show v
            expect (GridShape (3, 4)) (gridShape out)
            expect (Just "42") (blockAt out (BlockPos (1, 2)))
      )
    , ( "imapBlocks / a grid key and a pixel origin use different units"
      , do
            v <- require (generateBlocks (BlockSize 3 4) (Shape (5, 7)) const)
            let indexed = imapBlocks (,) v
            expect (Just (BlockPos (1, 1), PixelPos (3, 4))) (blockAt indexed (BlockPos (1, 1)))
      )
    , ( "imapBlocks / indices are block coordinates, including partial edges"
      , do
            v <- fixture
            let out = imapBlocks (\(BlockPos (i, j)) -> M.mapMatrix (const (10 * i + j))) v
            m <- require (reassemble out)
            expect (M.Shape (5, 7)) (M.shape m)
            expect [0, 1, 10, 11] [M.unsafeAt m (M.PixelPos p) | p <- [(2, 3), (2, 4), (3, 3), (4, 6)]]
      )
    , ( "reassemble / round trips small rectangles, empty axes and oversized blocks"
      , forM_ [BlockSize 1 1, BlockSize 2 3, BlockSize 4 4, BlockSize 8 9] $ \size@(BlockSize bh bw) ->
            forM_ [(h, w) | h <- [0 .. 7], w <- [0 .. 9]] $ \(h, w) -> do
                let m = M.generate h w cell
                v <- require (splitBlocks size m)
                expect (GridShape ((h + bh - 1) `div` bh, (w + bw - 1) `div` bw)) (gridShape v)
                out <- require (reassemble v)
                expect (M.Shape (h, w)) (M.shape out)
                expect (M.toList m) (M.toList out)
      )
    , ( "reassemble / reports the first wrong shape even when areas match"
      , do
            v <- fixture
            let broken = imapBlocks (\p m -> if p >= BlockPos (1, 0) then M.transpose m else m) v
            expect (Left (InvalidBlockShape (BlockPos (1, 0)) (Shape (2, 4)) (Shape (4, 2)))) (M.shape <$> reassemble broken)
      )
    ]
