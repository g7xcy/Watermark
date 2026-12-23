module JuicyPixelsSpec (tests) where

import qualified Codec.Picture as JP
import Control.Monad (forM_, unless)
import Data.Color (RGB (..))
import qualified Data.Image as I
import qualified Data.Matrix as M
import Data.Word (Word8)
import IO.Codec.JuicyPixels (fromRGB8, toRGB8)

expect :: (Eq a, Show a) => a -> a -> IO ()
expect expected actual =
    unless (expected == actual) $
        fail ("expected " ++ show expected ++ ", got " ++ show actual)

require :: Maybe a -> IO a
require = maybe (fail "invalid RGB8 test fixture") pure

-- The fixtures are built separately so matching errors cannot cancel out.
packed :: JP.Image JP.PixelRGB8
packed = JP.generateImage pixel 3 2
  where
    pixel x y = JP.PixelRGB8 n (100 + n) (255 - n)
      where
        n = fromIntegral (10 * y + x)

planes :: RGB [Word8]
planes =
    RGB
        [0, 1, 2, 10, 11, 12]
        [100, 101, 102, 110, 111, 112]
        [255, 254, 253, 245, 244, 243]

planar :: IO (I.ImageOfMatrix RGB Word8)
planar = require (traverse (M.fromList 2 3) planes >>= I.fromChannels)

checkPlanar :: I.ImageOfMatrix RGB Word8 -> IO ()
checkPlanar img = do
    expect (2, 3) (I.height img, I.width img)
    expect planes (fmap M.toList (I.channels img))

checkPacked :: JP.Image JP.PixelRGB8 -> IO ()
checkPacked img = do
    expect (3, 2) (JP.imageWidth img, JP.imageHeight img)
    forM_ [0, 1] $ \y ->
        forM_ [0, 1, 2] $ \x ->
            expect (JP.pixelAt packed x y) (JP.pixelAt img x y)

tests :: [(String, IO ())]
tests =
    [ ("fromRGB8 / separates RGB planes in row order", checkPlanar (fromRGB8 packed))
    , ("toRGB8 / interleaves RGB at (x, y)", planar >>= checkPacked . toRGB8)
    ,
        ( "toRGB8 / respects independent strides and offsets of all three views"
        , do
            let grid = M.generate 4 5 (\(M.PixelPos (i, j)) -> fromIntegral (10 * i + j))
            r <- require (M.subMatrix (M.PixelPos (1, 2)) (M.Shape (2, 3)) grid)
            g <- require (M.subMatrix (M.PixelPos (0, 1)) (M.Shape (2, 3)) (M.transpose grid))
            b <- require (M.fromList 2 3 [255, 128, 127, 2, 1, 0])
            img <- toRGB8 <$> require (I.fromRGB r g b)
            expect (3, 2) (JP.imageWidth img, JP.imageHeight img)
            expect
                [ JP.PixelRGB8 12 10 255
                , JP.PixelRGB8 13 20 128
                , JP.PixelRGB8 14 30 127
                , JP.PixelRGB8 22 11 2
                , JP.PixelRGB8 23 21 1
                , JP.PixelRGB8 24 31 0
                ]
                [JP.pixelAt img x y | y <- [0, 1], x <- [0, 1, 2]]
        )
    ,
        ( "fromRGB8 / keeps zero dimensions"
        , forM_ [(0, 0), (0, 3), (2, 0)] $ \(w, h) -> do
            let img = fromRGB8 (JP.generateImage (\_ _ -> error "empty image") w h)
            expect (h, w) (I.height img, I.width img)
            expect (RGB [] [] []) (fmap M.toList (I.channels img))
        )
    ,
        ( "toRGB8 / keeps zero dimensions"
        , forM_ [(0, 0), (0, 3), (2, 0)] $ \(w, h) -> do
            p <- require (M.fromList h w [] :: Maybe (M.Matrix Word8))
            img <- toRGB8 <$> require (I.fromRGB p p p)
            expect (w, h) (JP.imageWidth img, JP.imageHeight img)
        )
    , ("RGB8 / packed round trip", checkPacked (toRGB8 (fromRGB8 packed)))
    , ("RGB8 / planar round trip", planar >>= checkPlanar . fromRGB8 . toRGB8)
    ,
        ( "RGB8 / singleton, single row and single column round trips"
        , forM_ [(1, 1), (256, 1), (1, 256)] $ \(w, h) -> do
            let pixel x y = let n = fromIntegral (x + y) in JP.PixelRGB8 n (255 - n) 128
                img = toRGB8 (fromRGB8 (JP.generateImage pixel w h))
            expect (w, h) (JP.imageWidth img, JP.imageHeight img)
            forM_ [(x, y) | y <- [0 .. h - 1], x <- [0 .. w - 1]] $ \(x, y) ->
                expect (pixel x y) (JP.pixelAt img x y)
        )
    ]
