{- | Lossless byte and UTF-8 payloads for the bit stream used by "Watermark.QIM".
Each byte occupies eight consecutive bits, most significant bit first.
The caller supplies a finite stream with a bit count representable as an 'Int'.
There is no length field, padding or repetition in this format.
-}
module Watermark.Payload (
    PayloadError (..),
    bytesToBits,
    bitsToBytes,
    encodeText,
    decodeText,
) where

import Control.Monad ((>=>))
import Data.Bifunctor (first)
import Data.Bits (testBit)
import Data.Text (Text)
import Data.Text.Encoding (decodeUtf8', encodeUtf8)
import Data.Word (Word8)
import Watermark.QIM (Bit, fromBool, toBool)

import qualified Data.ByteString as BS

-- | Check byte alignment before checking UTF-8.
data PayloadError
    = -- | Total number of input bits, including the incomplete final byte.
      InvalidBitLength Int
    | -- | Whole bytes that do not form a valid UTF-8 sequence.
      InvalidUtf8
    deriving (Eq, Show)

{- | Preserve byte order and leading zeros. For example, @0x02@ produces
@00000010@. An empty byte string produces the empty list.
-}
bytesToBits :: BS.ByteString -> [Bit]
bytesToBits = fmap fromBool . concatMap toBits . BS.unpack

{- | Accept every whole sequence of bytes, including empty and binary data.
Report 'InvalidBitLength' for a partial byte without padding or truncating it.

> bitsToBytes (bytesToBits bytes) == Right bytes
-}
bitsToBytes :: [Bit] -> Either PayloadError BS.ByteString
bitsToBytes bits
    | rem l 8 /= 0 = Left $ InvalidBitLength l
    | otherwise = Right $ BS.unfoldr nextByte bits
    where
        l = length bits
        nextByte [] = Nothing
        nextByte xs =
            let (byte, rest) = splitAt 8 xs
             in Just (toWord8 (fmap toBool byte), rest)

{- | Encode the exact text in UTF-8 using the bit order of 'bytesToBits'.
Preserve embedded NULs. Do not normalize the text or insert a byte order mark.
-}
encodeText :: Text -> [Bit]
encodeText = bytesToBits . encodeUtf8

{- | Reject a partial byte first, then report 'InvalidUtf8' for malformed
UTF-8. Never substitute replacement characters for invalid input.

> decodeText (encodeText text) == Right text
-}
decodeText :: [Bit] -> Either PayloadError Text
decodeText = bitsToBytes >=> first (const InvalidUtf8) . decodeUtf8'

toBits :: Word8 -> [Bool]
toBits n = fmap (testBit n) [7, 6 .. 0]

toWord8 :: [Bool] -> Word8
toWord8 = foldl' (\acc x -> 2 * acc + if x then 1 else 0) 0
