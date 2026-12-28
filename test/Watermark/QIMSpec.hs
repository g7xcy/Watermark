module Watermark.QIMSpec (setup, embedTests, extractTests, laws) where

import Control.Monad (forM_, unless)
import Watermark.QIM
import Watermark.Support

setup :: [Test]
setup =
    [
        ( "mkStep / positive finite steps are unchanged"
        , forM_ [0.005, 0.04, 0.125, 1, 3.5] $ \d -> step d >>= expect d . stepSize
        )
    ,
        ( "mkStep / rejects zeros, negatives, infinities and NaN"
        , mapM_ (expect Nothing . mkStep) [0, -0, -0.25, 1 / 0, -(1 / 0), 0 / 0]
        )
    ]

-- Binary fractions make the exact midpoint cases independent of decimal rounding.
embedTests :: [Test]
embedTests =
    [
        ( "embedBit / nearest signed point has the requested label"
        , do
            s <- step 0.25
            forM_ [(0.11, 0, 0.25), (0.38, 0.5, 0.25), (-0.38, -0.5, -0.25), (-0.71, -0.5, -0.75), (1.42, 1.5, 1.25)] $
                \(x, z, o) -> do
                    near ("Zero at " ++ show x) z (embedBit s Zero x)
                    near ("One at " ++ show x) o (embedBit s One x)
        )
    ,
        ( "embedBit / ties select the larger point even below zero"
        , do
            s <- step 0.25
            forM_ [(Zero, -0.75, -0.5), (Zero, -0.25, 0), (Zero, 0.25, 0.5), (One, -0.5, -0.25), (One, 0, 0.25), (One, 0.5, 0.75)] $
                \(b, x, want) -> expect want (embedBit s b x)
        )
    ,
        ( "embedBit / varying the step changes the nearest valid point"
        , do
            s <- step 0.04
            near "positive" 0.12 (embedBit s One 0.107)
            near "negative" (-0.08) (embedBit s Zero (-0.107))
            t <- step 2
            near "large step" (-2) (embedBit t One (-0.107))
        )
    ]

extractTests :: [Test]
extractTests =
    [
        ( "extractBit / fixed labels without using embedBit"
        , do
            s <- step 0.25
            mapM_ (expect Zero . extractBit s) [-1.01, -0.6, -0.12, 0, 0.12, 0.39, 1.1]
            mapM_ (expect One . extractBit s) [-0.76, -0.35, -0.13, 0.24, 0.37, 0.74, 1.25]
        )
    ,
        ( "extractBit / exact midpoint belongs to the higher index"
        , do
            s <- step 0.25
            forM_ [(-0.625, Zero), (-0.375, One), (-0.125, Zero), (0.125, One), (0.375, Zero), (0.625, One)] $
                \(x, want) -> expect want (extractBit s x)
        )
    ,
        ( "extractBit / both sides of a decision boundary"
        , do
            s <- step 0.04
            forM_ [(0.01999, Zero), (0.02001, One), (-0.01999, Zero), (-0.02001, One)] $
                \(x, want) -> expect want (extractBit s x)
        )
    ,
        ( "extractBit / adjacent floating-point values around midpoints"
        , do
            -- A unit step keeps the input unchanged during normalization.
            s <- step 1
            forM_
                [ (0.49999999999999994, Zero)
                , (0.5, One)
                , (0.5000000000000001, One)
                , (-0.49999999999999994, Zero)
                , (-0.5, Zero)
                , (-0.5000000000000001, One)
                ]
                $ \(x, want) -> expect want (extractBit s x)
        )
    ]

samples :: (Step -> Bit -> Double -> IO ()) -> IO ()
samples check =
    forM_ [0.005, 0.04, 0.125, 0.25, 2] $ \d -> do
        s <- step d
        forM_ [Zero, One] $ \b ->
            forM_ [-128 .. 128 :: Int] $ \i -> check s b (fromIntegral i / 31)

laws :: [Test]
laws =
    [
        ( "QIM / embedding is idempotent and moves by at most one step"
        , samples $ \s b x -> do
            let y = embedBit s b x
                context = show (s, b, x, y)
            unless (abs (y - x) <= stepSize s + 1e-12) (fail ("excessive displacement " ++ context))
            near context y (embedBit s b y)
        )
    ,
        ( "QIM / recover both labels inside the open half-step radius"
        , samples $ \s b x -> do
            let y = embedBit s b x
            forM_ [-0.499, -0.2, 0, 0.2, 0.499] $ \r -> do
                let got = extractBit s (y + r * stepSize s)
                unless (got == b) (fail ("wrong label at " ++ show (s, b, x, y, r, got)))
        )
    ]
