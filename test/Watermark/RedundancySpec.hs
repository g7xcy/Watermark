module Watermark.RedundancySpec (majorityTests, encodeTests, decodeTests, laws) where

import Control.Monad (forM_, replicateM, when)
import Data.Bits (testBit)
import Data.Char (ord)
import Data.List.NonEmpty (NonEmpty (..))
import Watermark.QIM (Bit (..))
import Watermark.Redundancy
import Watermark.Support (Test, expect)

majorityTests :: [Test]
majorityTests =
    [
        ( "majority / a single vote decides either way"
        , forM_ [Zero, One] $ \bit -> expect (Just bit) (majority (bit :| []))
        )
    ,
        ( "majority / two equal votes are decisive"
        , forM_ [Zero, One] $ \bit -> expect (Just bit) (majority (bit :| [bit]))
        )
    ,
        ( "majority / a minority at either end cannot decide the outcome"
        , do
            expect (Just One) (majority (Zero :| [One, One, One, Zero]))
            expect (Just Zero) (majority (One :| [Zero, Zero, Zero, One]))
        )
    ,
        ( "majority / an even count can have a strict majority"
        , expect (Just One) (majority (Zero :| [One, One, One]))
        )
    ,
        ( "majority / ties are independent of order"
        , forM_ [Zero :| [One], One :| [Zero], One :| [Zero, Zero, One]] $
            expect Nothing . majority
        )
    ]

encodeTests :: [Test]
encodeTests =
    [
        ( "encodeRepeated / concatenate whole copies in message order"
        , expect (Right [One, Zero, Zero, One, Zero, Zero]) (encodeRepeated 2 [One, Zero, Zero])
        )
    ,
        ( "encodeRepeated / one copy preserves all bits"
        , expect (Right [Zero, One, Zero]) (encodeRepeated 1 [Zero, One, Zero])
        )
    ,
        ( "encodeRepeated / empty messages are valid"
        , expect (Right []) (encodeRepeated 3 [])
        )
    ,
        ( "encodeRepeated / validate the count even for empty input"
        , forM_ [0, -1, minBound] $ \r ->
            forM_ [[], [One]] $
                expect (Left (InvalidRepetitionCount r)) . encodeRepeated r
        )
    ]

-- Fixed received streams exercise decoding independently of the encoder.
decodeTests :: [Test]
decodeTests =
    [
        ( "decodeRepeated / one copy preserves all bits"
        , expect (Right [One, Zero, Zero]) (decodeRepeated 1 [One, Zero, Zero])
        )
    ,
        ( "decodeRepeated / empty input has no columns to vote on"
        , expect (Right []) (decodeRepeated 4 [])
        )
    ,
        ( "decodeRepeated / validate the count before the length"
        , forM_ [0, -2, minBound] $ \r ->
            forM_ [[], [One]] $
                expect (Left (InvalidRepetitionCount r)) . decodeRepeated r
        )
    ,
        ( "decodeRepeated / reject a partial copy before voting"
        , do
            expect (Left (InvalidEncodedLength 5 2)) (decodeRepeated 2 [One, Zero, Zero, One, Zero])
            expect (Left (InvalidEncodedLength 1 3)) (decodeRepeated 3 [One])
        )
    ,
        ( "decodeRepeated / each of 0011, 1111 and 1001 has one error"
        , let received = [Zero, Zero, One, One] ++ [One, One, One, One] ++ [One, Zero, Zero, One]
           in expect (Right [One, Zero, One, One]) (decodeRepeated 3 received)
        )
    ,
        ( "decodeRepeated / three good copies outvote one corrupted copy"
        , let received = [Zero, One] ++ [One, Zero] ++ [One, Zero] ++ [One, Zero]
           in expect (Right [One, Zero]) (decodeRepeated 4 received)
        )
    ,
        ( "decodeRepeated / report the first of several ties at a zero-based message index"
        , expect (Left (TiedVote 1)) (decodeRepeated 2 [One, Zero, One, One, One, Zero])
        )
    ,
        ( "decodeRepeated / a tie can occur at the first bit"
        , expect (Left (TiedVote 0)) (decodeRepeated 4 [Zero, One, One, Zero])
        )
    ,
        ( "decodeRepeated / a wrong majority can still be decisive"
        , expect (Right [Zero]) (decodeRepeated 3 [One, Zero, Zero])
        )
    ]

laws :: [Test]
laws =
    [
        ( "repetition / length and round trip for all messages up to five bits"
        , forM_ [0 .. 5] $ \width ->
            forM_ (replicateM width [Zero, One]) $ \message ->
                forM_ [1 .. 5] $ \r -> do
                    let encoded = encodeRepeated r message
                    expect (Right (r * width)) (length <$> encoded)
                    expect (Right message) (encoded >>= decodeRepeated r)
        )
    ,
        ( "repetition / five copies tolerate any two flipped votes in one column"
        , forM_ [(Zero, One), (One, Zero)] $ \(correct, wrong) ->
            forM_ (replicateM 5 [correct, wrong]) $ \votes ->
                when (length (filter (== wrong) votes) <= 2) $
                    expect (Right [correct]) (decodeRepeated 5 votes)
        )
    ,
        ( "repetition / 800 copies of a 72-bit message fill 57600 carriers"
        , do
            let message = [if testBit (ord c) i then One else Zero | c <- "Frederica", i <- [7, 6 .. 0]]
                encoded = encodeRepeated 800 message
            expect (Right 57600) (length <$> encoded)
            expect (Right message) (encoded >>= decodeRepeated 800)
        )
    ]
