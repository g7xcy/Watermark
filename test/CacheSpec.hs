module CacheSpec (tests) where

import Control.Exception (evaluate)
import Control.Monad (forM_, unless)
import Data.BlockView
import Data.Cache.Memoizer (noCache)
import Data.Cache.Vector (gridCache, vectorCache)
import System.Mem.StableName (makeStableName)

expect :: (Eq a, Show a) => a -> a -> IO ()
expect x y = unless (x == y) (fail ("expected " ++ show x ++ ", got " ++ show y))

-- Observe sharing of a demanded heap object, independently of value equality.
-- Keep the lookup opaque to avoid comparing a single optimized expression.
{-# NOINLINE demand #-}
demand :: (Int -> [Int]) -> Int -> IO [Int]
demand f k = evaluate (f k)

tests :: [(String, IO ())]
tests =
    [ ( "noCache / works with arbitrary key and value types"
      , expect "abc" (noCache reverse "cba")
      )
    , ( "vectorCache / does not evaluate unrelated slots"
      , do
            let fetch = vectorCache 7 (\k -> if k == 5 then "ok" else error "forced another slot")
            expect "ok" (fetch 5)
      )
    , ( "vectorCache / repeated access shares the demanded result"
      , do
            let fetch = vectorCache 4 (\k -> [k .. k + 3])
            a <- demand fetch 2
            first <- makeStableName a
            b <- demand fetch 2
            second <- makeStableName b
            expect [2, 3, 4, 5] a
            expect a b
            expect True (first == second)
      )
    , ( "vectorCache / negative, empty and out-of-range keys keep their meaning"
      , forM_ [-1, 0, 4] $ \n -> do
            let fetch = vectorCache n show
            forM_ [-1, 0, 3, 4, maxBound] $ \k -> expect (show k) (fetch k)
      )
    , ( "gridCache / rectangular rows do not alias invalid columns"
      , do
            let fetch = gridCache (GridShape (2, 3)) id
            forM_ [(i, j) | i <- [-1 .. 2], j <- [-1 .. 3]] $ \p -> expect (BlockPos p) (fetch (BlockPos p))
      )
    , ( "gridCache / empty and overflowing grids bypass the table"
      , forM_ [(0, 4), (3, 0), (-1, 2), (maxBound, 2)] $ \dims ->
            expect (BlockPos (0, 1)) (gridCache (GridShape dims) id (BlockPos (0, 1)))
      )
    , ( "memoizeView / applying a cache after fmap preserves layout, bounds and values"
      , do
            raw <- either (fail . show) pure (generateBlocks (BlockSize 2 3) (Shape (5, 7)) (,))
            let v = fmap show raw
                out = memoizeView (gridCache (gridShape v)) v
            expect (originalShape v, blockSize v, gridShape v) (originalShape out, blockSize out, gridShape out)
            forM_ [(i, j) | i <- [-1 .. 3], j <- [-1 .. 3]] $ \p ->
                expect (blockAt v (BlockPos p)) (blockAt out (BlockPos p))
      )
    , ( "memoizeView / repeated lookups share a transformed block"
      , do
            raw <- either (fail . show) pure (generateBlocks (BlockSize 1 1) (Shape (2, 3)) const)
            let v = fmap (\(PixelPos (i, j)) -> [i, j, i + j]) raw
                cached = memoizeView (gridCache (gridShape v)) v
                fetch j = maybe (error "missing block") id (blockAt cached (BlockPos (1, j)))
            a <- demand fetch 2
            first <- makeStableName a
            _ <- demand fetch 0
            b <- demand fetch 2
            second <- makeStableName b
            expect [1, 2, 3] a
            expect a b
            expect True (first == second)
      )
    , ( "memoizeView / noCache leaves all unrequested blocks unevaluated"
      , do
            let build p _ = if p == PixelPos (1, 0) then "ok" else error "unexpected block"
            raw <- either (fail . show) pure (generateBlocks (BlockSize 1 1) (Shape (2, 3)) build)
            expect (Just "ok") (blockAt (memoizeView noCache raw) (BlockPos (1, 0)))
      )
    ]
