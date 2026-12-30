{- | Plan a full carrier stream for one nonempty message. A final partial
copy contributes votes at the beginning of the message. All bit lists
must be finite, with lengths representable as 'Int'.

Keep the original message length alongside the image plan. The image
plan records the encoded length, which includes the partial copy.
-}
module Watermark.Fill (
    FillPlan,
    FillError (..),
    planFill,
    fillCapacity,
    messageBitCount,
    fullCopies,
    tailBitCount,
    encodeFilled,
    decodeFilled,
) where

import Data.List.NonEmpty (NonEmpty ((:|)))
import Data.Semigroup (stimes)
import Watermark.QIM (Bit)
import Watermark.Redundancy (RedundancyError (TiedVote), majority)

{- | Capacity, message length, whole copies and trailing prefix length.
Only 'planFill' constructs a plan. It stores no payload bits.

The last partial copy trails the complete copies in the stream.
It is a prefix because it starts at the first bit of the message.
For example, @test_message@ takes 96 bits in UTF-8. With 216 carriers
the layout is @test_message | test_message | tes@ (separators for
display only). The 24 bits of @tes@ give positions 0 through 23
one extra vote each.
-}
data FillPlan
    = FillPlan
        !Int -- capacity
        !Int -- message length
        !Int -- complete copies
        !Int -- prefix length in bits
    deriving (Eq, Show)

-- | All lengths and positions are measured in bits.
data FillError
    = -- | Negative carrier capacity.
      InvalidFillCapacity Int
    | -- | Nonpositive original message length.
      InvalidMessageLength Int
    | -- | Required message length, then available capacity.
      MessageTooLong Int Int
    | -- | Expected length, then actual length, at either codec boundary.
      FillLengthMismatch Int Int
    | -- | The first tied vote in original message order.
      VotingFailed RedundancyError
    deriving (Eq, Show)

-- | Total number of carriers to occupy.
fillCapacity :: FillPlan -> Int
fillCapacity (FillPlan size _ _ _) = size

-- | Original message length, before any repetition.
messageBitCount :: FillPlan -> Int
messageBitCount (FillPlan _ width _ _) = width

-- | Number of complete copies, including the original. Always positive.
fullCopies :: FillPlan -> Int
fullCopies (FillPlan _ _ copies _) = copies

{- | Length in bits of the prefix appended after the complete copies.
For @test_message@, 192 carriers fit two copies exactly. At 216 the
prefix is @tes@. At 218 it also includes the first two bits (@01@)
of the next @t@.

> fmap tailBitCount (planFill 192 96) == Right 0
> fmap tailBitCount (planFill 216 96) == Right 24
> fmap tailBitCount (planFill 218 96) == Right 26
-}
tailBitCount :: FillPlan -> Int
tailBitCount (FillPlan _ _ _ extra) = extra

{- | Check capacity, positive message length and room for at least one
complete copy, in that order. Planning must work without allocating bits.

> fmap fullCopies (planFill 8 3) == Right 2
> fmap tailBitCount (planFill 8 3) == Right 2
-}
planFill :: Int -> Int -> Either FillError FillPlan
planFill capacity messageLength
    | capacity < 0 = Left $ InvalidFillCapacity capacity
    | messageLength <= 0 = Left $ InvalidMessageLength messageLength
    | messageLength > capacity = Left $ MessageTooLong messageLength capacity
    | otherwise =
        Right $ FillPlan capacity messageLength (quot capacity messageLength) (rem capacity messageLength)

{- | Require exactly 'messageBitCount' input bits. Repeat the complete
message in order, then its prefix, to occupy exactly 'fillCapacity' bits.
For example, @100@ in eight carriers gives @10010010@.
-}
encodeFilled :: FillPlan -> [Bit] -> Either FillError [Bit]
encodeFilled (FillPlan _ expectedLength copies tailBits) message
    | expectedLength /= messageLength = Left $ FillLengthMismatch expectedLength messageLength
    | otherwise = Right copiedMessages
    where
        messageLength = length message
        copiedMessages = stimes copies message <> take tailBits message

{- | Check the entire received length against 'fillCapacity' before voting.
Count only the votes present at each position. A tie at position @i@
gives @Left (VotingFailed (TiedVote i))@, with positions starting at zero.
A strict majority can still be wrong.

> encodeFilled p xs >>= decodeFilled p  -- Right xs for a matching message
-}
decodeFilled :: FillPlan -> [Bit] -> Either FillError [Bit]
decodeFilled (FillPlan capacity expectedLength copies tailBits) received
    | capacity /= receivedLength = Left $ FillLengthMismatch capacity receivedLength
    | otherwise =
        let
            (completeBits, trailingBits) = splitAt (capacity - tailBits) received
            (firstCopy, remainingBits) = splitAt expectedLength completeBits
            remainingCopies = splitCopies expectedLength (copies - 1) remainingBits
            initialVotes = fmap (: []) trailingBits <> repeat []
            remainingVotes = foldr (zipWith (:)) initialVotes remainingCopies
            indexedBallots = zip [0 ..] (zipWith (:|) firstCopy remainingVotes)
         in
            traverse vote indexedBallots
    where
        receivedLength = length received
        splitCopies width count bits
            | count == 0 = []
            | otherwise = take width bits : splitCopies width (count - 1) (drop width bits)

-- Keep the message index while a tie can still be traced to its ballot.
vote :: (Int, NonEmpty Bit) -> Either FillError Bit
vote (i, votes) = case majority votes of
    Nothing -> Left $ VotingFailed (TiedVote i)
    Just bit -> Right bit
