{- | Repeat whole messages before embedding and vote after extraction.
The caller supplies the same positive copy count on both sides.
All bit streams are finite. Keep the copy count alongside the image plan.
-}
module Watermark.Redundancy (
    RedundancyError (..),
    majority,
    encodeRepeated,
    decodeRepeated,
) where

import Data.List.NonEmpty (NonEmpty (..))
import Data.Semigroup (stimes)
import Watermark.QIM (Bit (..))

-- | Errors are reported in the order below.
data RedundancyError
    = -- | The supplied copy count is zero or negative.
      InvalidRepetitionCount Int
    | -- | Total received length in bits, followed by the requested copy count.
      InvalidEncodedLength Int Int
    | -- | First tied position in the original message, counted from zero.
      TiedVote Int
    deriving (Eq, Show)

{- | Choose the bit with strictly more than half the votes.
A tie gives 'Nothing'. The type rules out an empty ballot.
A strict fold adds one for 'One' and subtracts one for 'Zero'.
The sign of the final balance decides the result.
-}
majority :: NonEmpty Bit -> Maybe Bit
majority votes =
    let balance = foldl' (\acc x -> if x == Zero then acc - 1 else acc + 1) (0 :: Integer) votes
     in f balance
    where
        f x
            | x == 0 = Nothing
            | x < 0 = Just Zero
            | otherwise = Just One

-- Keep the message index while a tie can still be traced to its ballot.
vote :: (Int, NonEmpty Bit) -> Either RedundancyError Bit
vote (i, votes) = case majority votes of
    Nothing -> Left (TiedVote i)
    Just bit -> Right bit

{- | Concatenate the requested number of complete copies in order.
One copy preserves the message. An empty message is valid for every
positive count. Reject a nonpositive count even for an empty message.

>>> encodeRepeated 2 [One, Zero, Zero]
Right [One,Zero,Zero,One,Zero,Zero]
-}
encodeRepeated :: Int -> [Bit] -> Either RedundancyError [Bit]
encodeRepeated copies message
    | copies <= 0 = Left (InvalidRepetitionCount copies)
    | null message = Right []
    | otherwise = Right $ stimes copies message

{- | Check the copy count, then require the received length to be
divisible by it. Split into equally wide copies and vote at each message
position. Report the first tie. Empty input with a positive count decodes
to an empty message. A successful vote does not verify the payload.

The decoder checks the length of the finite input before voting.
The first copy supplies one vote at each position. Collecting the
remaining votes by position also handles a single copy, for which
each ballot has an empty tail.

>>> decodeRepeated 2 [One, Zero, One, One, One, Zero]
Left (TiedVote 1)

>>> encodeRepeated 3 [One, Zero] >>= decodeRepeated 3
Right [One,Zero]

The round trip holds for positive @r@ when the encoded length fits in 'Int'.

> (encodeRepeated r xs >>= decodeRepeated r) == Right xs
-}
decodeRepeated :: Int -> [Bit] -> Either RedundancyError [Bit]
decodeRepeated copies received
    | copies <= 0 = Left (InvalidRepetitionCount copies)
    | null received = Right []
    | remainder /= 0 = Left (InvalidEncodedLength total copies)
    | otherwise =
        let
            (firstCopy, remainingBits) = splitAt messageLength received
            remainingCopies = splitCopies messageLength (copies - 1) remainingBits
            remainingVotes = foldr (zipWith (:)) (replicate messageLength []) remainingCopies
            indexedBallots = zip [0 ..] (zipWith (:|) firstCopy remainingVotes)
         in
            traverse vote indexedBallots
    where
        total = length received
        (messageLength, remainder) = quotRem total copies
        splitCopies width count bits
            | count == 0 = []
            | otherwise = take width bits : splitCopies width (count - 1) (drop width bits)
