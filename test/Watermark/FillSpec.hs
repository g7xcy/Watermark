module Watermark.FillSpec (
    planTests,
    encodeTests,
    decodeTests,
    laws,
    endToEnd,
    tests,
) where

import Control.Monad (forM_, replicateM)
import Data.Bifunctor (first)
import Data.BlockView (BlockSize (..))
import Data.Color (RGB (..), WithAlpha (..))
import Data.Matrix (Shape (..))
import IO.IO (readRGBA8, writePngRGBA8)
import ImageIOSpec (withImageFile)
import Watermark.Embedding (Picture, embedWith, extract)
import Watermark.Fill
import Watermark.Payload (decodeText, encodeText)
import Watermark.Plan (bitCount, capacity, planWith)
import Watermark.QIM (Bit (..))
import Watermark.Redundancy (RedundancyError (TiedVote), decodeRepeated)
import Watermark.Support (Test, expect, step)

import qualified Data.Image as I
import qualified Data.Text as T

requireRight :: (Show e) => Either e a -> IO a
requireRight = either (fail . show) pure

-- Each fixed stream is supplied independently of the encoder.
bits :: String -> [Bit]
bits = map digit . filter (/= ' ')
    where
        digit '0' = Zero
        digit '1' = One
        digit c = error ("invalid bit in fixture " ++ show c)

checkPlan :: Int -> Int -> Int -> Int -> IO ()
checkPlan size width copies extra = do
    p <- requireRight (planFill size width)
    expect (size, width) (fillCapacity p, messageBitCount p)
    expect (copies, extra) (fullCopies p, tailBitCount p)

planTests :: [Test]
planTests =
    [
        ( "planFill / validate capacity before message length"
        , forM_ [minBound, -1] $ \n ->
            forM_ [0, 3] $ \width ->
                expect (Left (InvalidFillCapacity n)) (planFill n width)
        )
    ,
        ( "planFill / a prefix of an empty message cannot fill a carrier"
        , forM_ [minBound, -1, 0] $ \n ->
            forM_ [0, 8] $ \size ->
                expect (Left (InvalidMessageLength n)) (planFill size n)
        )
    ,
        ( "planFill / require room for the entire first copy"
        , forM_ [0, 2] $ \size ->
            expect (Left (MessageTooLong 3 size)) (planFill size 3)
        )
    ,
        ( "planFill / exact fits include the original"
        , do
            checkPlan 3 3 1 0
            checkPlan 9 3 3 0
            checkPlan 192 96 2 0
        )
    ,
        ( "planFill / prefix boundaries and partial bytes"
        , do
            checkPlan 7 3 2 1
            checkPlan 8 3 2 2
            -- Two copies of test_message, then "tes" or "tes" plus two bits.
            checkPlan 216 96 2 24
            checkPlan 218 96 2 26
        )
    ,
        ( "planFill / 3195 by 5901 with 4 by 4 carriers"
        , do
            s <- step 0.02
            probe <- requireRight (planWith (BlockSize 4 4) s 0 (Shape (5901, 3195)))
            expect 1177050 (capacity probe)
            checkPlan (capacity probe) 96 12260 90
        )
    ,
        ( "planFill / plan at Int limits without allocating a bit stream"
        , do
            checkPlan maxBound 1 maxBound 0
            checkPlan maxBound (maxBound - 1) 1 1
        )
    ]

encodeTests :: [Test]
encodeTests =
    [
        ( "encodeFilled / a single copy preserves order"
        , do
            p <- requireRight (planFill 3 3)
            expect (Right (bits "100")) (encodeFilled p (bits "100"))
        )
    ,
        ( "encodeFilled / exact fit has no extra copy"
        , do
            p <- requireRight (planFill 6 3)
            expect (Right (bits "100 100")) (encodeFilled p (bits "100"))
        )
    ,
        ( "encodeFilled / append the prefix in message order"
        , do
            p <- requireRight (planFill 8 3)
            expect (Right (bits "100 100 10")) (encodeFilled p (bits "100"))
            let message = encodeText (T.pack "test_message")
            longer <- requireRight (planFill 218 (length message))
            stream <- requireRight (encodeFilled longer message)
            expect (bits "01110100 01100101 01110011 01") (drop 192 stream)
        )
    ,
        ( "encodeFilled / a plan cannot silently change the message width"
        , do
            p <- requireRight (planFill 8 3)
            forM_ [0, 2, 4] $ \n ->
                expect (Left (FillLengthMismatch 3 n)) (encodeFilled p (replicate n Zero))
        )
    ]

checkDecode :: Int -> String -> Either FillError [Bit] -> IO ()
checkDecode width stream wanted = do
    let received = bits stream
    p <- requireRight (planFill (length received) width)
    expect wanted (decodeFilled p received)

decodeTests :: [Test]
decodeTests =
    [
        ( "decodeFilled / a single complete copy"
        , checkDecode 3 "100" (Right (bits "100"))
        )
    ,
        ( "decodeFilled / a single copy and a conflicting partial copy"
        , checkDecode 3 "100 11" (Left (VotingFailed (TiedVote 1)))
        )
    ,
        ( "decodeFilled / two extra votes resolve two different ties"
        , checkDecode 3 "100 010 10" (Right (bits "100"))
        )
    ,
        ( "decodeFilled / a wrong prefix can be outvoted"
        , checkDecode 3 "100 100 01" (Right (bits "100"))
        )
    ,
        ( "decodeFilled / the prefix can also create a tie"
        , checkDecode 3 "100 100 000 0" (Left (VotingFailed (TiedVote 0)))
        )
    ,
        ( "decodeFilled / no invented votes for the missing suffix"
        , checkDecode 3 "100 011 10" (Left (VotingFailed (TiedVote 2)))
        )
    ,
        ( "decodeFilled / first tie in message order after counting every vote"
        , checkDecode 3 "111 000 1" (Left (VotingFailed (TiedVote 1)))
        )
    ,
        ( "decodeFilled / one-bit messages can have many votes"
        , checkDecode 1 "10011" (Right [One])
        )
    ,
        ( "decodeFilled / reject short or long input before voting"
        , do
            p <- requireRight (planFill 8 3)
            forM_ ["", "100 011 1", "100 011 100"] $ \stream -> do
                let received = bits stream
                expect
                    (Left (FillLengthMismatch 8 (length received)))
                    (decodeFilled p received)
        )
    ]

laws :: [Test]
laws =
    [
        ( "fill / every short message round trips at each possible tail length"
        , forM_ [1 .. 5] $ \width ->
            forM_ (replicateM width [Zero, One]) $ \message ->
                forM_ [width .. 4 * width - 1] $ \size -> do
                    p <- requireRight (planFill size width)
                    let sent = encodeFilled p message
                    expect (Right size) (length <$> sent)
                    expect (Right message) (sent >>= decodeFilled p)
        )
    ,
        ( "fill / exact fits agree with decodeRepeated even on damaged streams"
        , forM_ [1 .. 3] $ \width ->
            forM_ [1 .. 3] $ \copies -> do
                let size = width * copies
                p <- requireRight (planFill size width)
                forM_ (replicateM size [Zero, One]) $ \received ->
                    expect
                        (first VotingFailed (decodeRepeated copies received))
                        (decodeFilled p received)
        )
    ]

-- Restore only the first four pixel rows to the unmarked grey.
eraseTopBand :: Picture -> Picture
eraseTopBand pic =
    let
        WithAlpha rgb opacity = I.channels pic
        restore plane pos@(row, _)
            | row < 4 = 128
            | otherwise = I.unsafeSampleAt plane pos
     in
        I.generateImage (I.height pic) (I.width pic) $
            WithAlpha (fmap restore rgb) (I.unsafeSampleAt opacity)

endToEnd :: [Test]
endToEnd =
    [
        ( "fill / the 24-bit prefix of test_message resolves ties after PNG read-back"
        , withImageFile "fill.png" $ \path -> do
            let
                name = T.pack "test_message"
                message = encodeText name
                grey = const 128
                source = I.generateImage 36 96 (WithAlpha (RGB grey grey grey) (const 255))
                size = BlockSize 4 4
            s <- step 0.02
            probe <- requireRight (planWith size s 0 (Shape (36, 96)))
            expect 96 (length message)
            layout <- requireRight (planFill (capacity probe) (length message))
            expect (2, 24) (fullCopies layout, tailBitCount layout)
            sent <- requireRight (encodeFilled layout message)
            expect (encodeText (T.pack "tes")) (drop 192 sent)
            (marked, plan) <- requireRight (embedWith size s sent source)
            expect (216, 216) (bitCount plan, capacity plan)
            writePngRGBA8 path marked
            saved <- readRGBA8 path >>= either fail pure
            expect (Right sent) (extract plan saved)
            received <- requireRight (extract plan (eraseTopBand saved))
            expect (replicate 24 Zero ++ drop 24 sent) received
            expect 13 (length (filter id (zipWith (/=) sent received)))
            expect (Left (TiedVote 1)) (decodeRepeated 2 (take 192 received))
            restored <- requireRight (decodeFilled layout received)
            expect message restored
            expect (Right name) (decodeText restored)
        )
    ]

tests :: [Test]
tests = planTests ++ encodeTests ++ decodeTests ++ laws ++ endToEnd
