{-# LANGUAGE OverloadedStrings #-}

module Watermark.PayloadSpec (
    bytesToBitsTests,
    bitsToBytesTests,
    encodeTests,
    decodeTests,
    endToEnd,
    tests,
) where

import Control.Monad (forM_)
import Data.ByteString (ByteString)
import Data.Color (RGB (..), WithAlpha (..))
import Data.Text (Text)
import IO.IO (readRGBA8, writePngRGBA8)
import ImageIOSpec (withImageFile)
import Watermark.Embedding (Picture, embed, extract)
import Watermark.Payload
import Watermark.Plan (bitCount, capacity)
import Watermark.QIM (Bit (..))
import Watermark.Redundancy (decodeRepeated, encodeRepeated)
import Watermark.Support (Test, expect)

import qualified Data.ByteString as BS
import qualified Data.Image as I

-- Read literal test vectors. Spaces only separate octets for the reader.
wire :: String -> [Bit]
wire = map bit . filter (/= ' ')
    where
        bit '0' = Zero
        bit '1' = One
        bit c = error ("invalid test digit " ++ show c)

binary :: ByteString
binary = BS.pack [0x00, 0x82, 0x01, 0xff]

binaryBits :: [Bit]
binaryBits = wire "00000000 10000010 00000001 11111111"

fredericaBits :: [Bit]
fredericaBits =
    wire "01100110 01110010 01100101 01100100 01100101 01110010 01101001 01100011 01100001"

-- Fixed inputs keep each decoder test independent of its encoder.
textVectors :: [(Text, [Bit])]
textVectors =
    [ ("", [])
    , ("frederica", fredericaBits)
    , ("é", wire "11000011 10101001")
    , ("芋泥", wire "11101000 10001010 10001011 11100110 10110011 10100101")
    , ("🐉", wire "11110000 10011111 10010000 10001001")
    , ("a\NULb", wire "01100001 00000000 01100010")
    , ("e\x0301", wire "01100101 11001100 10000001")
    , ("\xfeff", wire "11101111 10111011 10111111")
    , ("\xfffd", wire "11101111 10111111 10111101")
    ]

bytesToBitsTests :: [Test]
bytesToBitsTests =
    [ ("bytesToBits / empty", expect [] (bytesToBits BS.empty))
    ,
        ( "bytesToBits / retain byte order, leading zeros and high bits"
        , expect binaryBits (bytesToBits binary)
        )
    ,
        ( "bytesToBits / each of the eight positions has the expected weight"
        , forM_ (zip [0 .. 7] [128, 64, 32, 16, 8, 4, 2, 1]) $ \(i, byte) ->
            let expected = replicate i Zero ++ [One] ++ replicate (7 - i) Zero
             in expect expected (bytesToBits (BS.singleton byte))
        )
    ]

bitsToBytesTests :: [Test]
bitsToBytesTests =
    [ ("bitsToBytes / empty", expect (Right BS.empty) (bitsToBytes []))
    ,
        ( "bitsToBytes / arbitrary binary including invalid UTF-8"
        , expect (Right binary) (bitsToBytes binaryBits)
        )
    ,
        ( "bitsToBytes / every incomplete suffix reports the entire input length"
        , forM_ [0, 8, 16] $ \prefix ->
            forM_ [1 .. 7] $ \suffix -> do
                let n = prefix + suffix
                expect (Left (InvalidBitLength n)) (bitsToBytes (replicate n One))
        )
    ]

encodeTests :: [Test]
encodeTests =
    [
        ( "encodeText / exact UTF-8 for one- through four-byte characters"
        , forM_ textVectors $ \(message, bits) -> expect bits (encodeText message)
        )
    ,
        ( "encodeText / count bytes across mixed character widths"
        , expect 112 (length (encodeText "abé芋泥🐉"))
        )
    ]

decodeTests :: [Test]
decodeTests =
    [
        ( "decodeText / preserve exact code points including NUL, BOM and U+FFFD"
        , forM_ textVectors $ \(message, bits) -> expect (Right message) (decodeText bits)
        )
    ,
        ( "decodeText / check alignment before an invalid UTF-8 prefix"
        , do
            expect (Left (InvalidBitLength 7)) (decodeText (replicate 7 Zero))
            expect (Left (InvalidBitLength 9)) (decodeText (replicate 9 One))
        )
    ,
        ( "decodeText / reject malformed UTF-8 without replacing or discarding bytes"
        , forM_
            [ "10000000" -- lone continuation
            , "11100010 10000010" -- truncated character
            , "11000000 10000000" -- overlong NUL
            , "11101101 10100000 10000000" -- surrogate
            , "11110100 10010000 10000000 10000000" -- above U+10FFFF
            , "01100001 11000011 00101000" -- valid prefix, broken continuation
            ]
            $ expect (Left InvalidUtf8) . decodeText . wire
        )
    ]

laws :: [Test]
laws =
    [
        ( "payload / all 256 byte values individually and in sequence"
        , let check bytes = do
                let bits = bytesToBits bytes
                expect (8 * BS.length bytes) (length bits)
                expect (Right bytes) (bitsToBytes bits)
           in do
                forM_ [0 .. 255] (check . BS.singleton)
                check (BS.pack [0 .. 255])
        )
    ,
        ( "payload / mixed scripts and an embedded NUL survive a text round trip"
        , let message = "frederica\NUL芋泥🐉"
           in expect (Right message) (decodeText (encodeText message))
        )
    ]

-- Each 16-row band contains four rows of 18 carriers. Keep the alpha plane.
eraseMiddleCopy :: Picture -> Picture
eraseMiddleCopy pic =
    let
        WithAlpha rgb opacity = I.channels pic
        restore plane pos@(row, _)
            | row >= 16 && row < 32 = 128
            | otherwise = I.unsafeSampleAt plane pos
     in
        I.generateImage (I.height pic) (I.width pic) $
            WithAlpha (fmap restore rgb) (I.unsafeSampleAt opacity)

requireRight :: (Show e) => Either e a -> IO a
requireRight = either (fail . show) pure

recoverFromPng :: [Bit] -> IO [Bit]
recoverFromPng message = withImageFile "payload.png" $ \path -> do
    let
        grey = const 128
        source = I.generateImage 48 72 (WithAlpha (RGB grey grey grey) (const 255))
    sent <- requireRight (encodeRepeated 3 message)
    (marked, plan) <- requireRight (embed sent source)
    expect (216, 216) (bitCount plan, capacity plan)
    writePngRGBA8 path marked
    saved <- readRGBA8 path >>= either fail pure
    expect (Right sent) (extract plan saved)
    received <- requireRight (extract plan (eraseMiddleCopy saved))
    -- Flat grey reads as Zero for this carrier. Require actual corruption.
    expect (message ++ replicate 72 Zero ++ message) received
    voted <- requireRight (decodeRepeated 3 received)
    expect message voted
    pure voted

endToEnd :: [Test]
endToEnd =
    [
        ( "payload / recover frederica from PNG after erasing the middle copy"
        , do
            let message = encodeText "frederica"
            expect fredericaBits message
            voted <- recoverFromPng message
            expect (Right "frederica") (decodeText voted)
        )
    ]

tests :: [Test]
tests = bytesToBitsTests ++ bitsToBytesTests ++ encodeTests ++ decodeTests ++ laws ++ endToEnd
