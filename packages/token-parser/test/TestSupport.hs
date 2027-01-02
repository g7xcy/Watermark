module TestSupport (Test, expect) where

import Control.Monad (unless)

type Test = (String, IO ())

expect :: (Eq a, Show a) => a -> a -> IO ()
expect expected actual =
    unless (expected == actual) $
        fail ("expected " ++ show expected ++ ", got " ++ show actual)
