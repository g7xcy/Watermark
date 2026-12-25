module RGBASpec (codecTests, ioTests) where

import qualified Codec.Picture as JP
import Control.Monad (forM_, unless)
import Data.Color (RGB (..), RGBA, WithAlpha (..))
import qualified Data.Image as I
import qualified Data.Matrix as M
import Data.Word (Word8)
import IO.Codec.JuicyPixels (decodeRGBA8, fromRGBA8, toRGBA8)
import IO.IO (readRGBA8, writePngRGBA8)
import ImageIOSpec (withImageFile)
import System.Directory (removeFile)
import System.IO.Error (tryIOError)

expect :: (Eq a, Show a) => a -> a -> IO ()
expect want got = unless (want == got) (fail ("expected " ++ show want ++ ", got " ++ show got))

require :: Maybe a -> IO a
require = maybe (fail "bad test fixture") pure

reject :: Either String a -> IO ()
reject (Left msg) | not (null msg) = pure ()
reject _ = fail "expected Left with a message"

-- Two independent representations prevent a matching encoder/decoder bug
-- from cancelling out, especially at alpha = 0.
pixels :: [JP.PixelRGBA8]
pixels =
    [ JP.PixelRGBA8 1 11 21 0
    , JP.PixelRGBA8 2 12 22 1
    , JP.PixelRGBA8 3 13 23 127
    , JP.PixelRGBA8 4 14 24 128
    , JP.PixelRGBA8 5 15 25 254
    , JP.PixelRGBA8 6 16 26 255
    ]

packed :: JP.Image JP.PixelRGBA8
packed = JP.generateImage (\x y -> pixels !! (3 * y + x)) 3 2

planes :: RGBA [Word8]
planes = WithAlpha (RGB [1 .. 6] [11 .. 16] [21 .. 26]) [0, 1, 127, 128, 254, 255]

planar :: IO (I.ImageOfMatrix RGBA Word8)
planar = require (traverse (M.fromList 2 3) planes >>= I.fromChannels)

checkPlanes :: I.ImageOfMatrix RGBA Word8 -> IO ()
checkPlanes img = do
    expect (2, 3) (I.height img, I.width img)
    expect planes (fmap M.toList (I.channels img))

checkPixels :: JP.Image JP.PixelRGBA8 -> IO ()
checkPixels img = do
    expect (3, 2) (JP.imageWidth img, JP.imageHeight img)
    expect pixels [JP.pixelAt img x y | y <- [0, 1], x <- [0 .. 2]]

codecTests :: [(String, IO ())]
codecTests =
    [ ("fromRGBA8 / deinterleave without premultiplication", checkPlanes (fromRGBA8 packed))
    , ("toRGBA8 / pack planar bytes in RGBA order", planar >>= checkPixels . toRGBA8)
    , ("decodeRGBA8 / accepts RGBA8", either fail checkPlanes (decodeRGBA8 (JP.ImageRGBA8 packed)))
    ,
        ( "decodeRGBA8 / rejects RGB8, Gray8 and RGBA16"
        , do
            reject (decodeRGBA8 (JP.ImageRGB8 (JP.generateImage (\_ _ -> JP.PixelRGB8 1 2 3) 1 1)))
            reject (decodeRGBA8 (JP.ImageY8 (JP.generateImage (\_ _ -> 9) 1 1)))
            reject (decodeRGBA8 (JP.ImageRGBA16 (JP.generateImage (\_ _ -> JP.PixelRGBA16 300 400 500 600) 1 1)))
        )
    ,
        ( "toRGBA8 / transposed color and cropped alpha have independent strides"
        , do
            let grid = M.generate 4 5 (\(M.PixelPos (i, j)) -> fromIntegral (10 * i + j) :: Word8)
                crop i j = require . M.subMatrix (M.PixelPos (i, j)) (M.Shape (2, 3))
            r <- crop 1 2 grid
            g <- crop 0 1 (M.transpose grid)
            a <- crop 2 1 grid
            img <- require (I.fromChannels (WithAlpha (RGB r g (M.mapMatrix (+ 100) r)) a))
            let out = toRGBA8 img
            expect (3, 2) (JP.imageWidth out, JP.imageHeight out)
            expect (JP.PixelRGBA8 12 10 112 21) (JP.pixelAt out 0 0)
            expect (JP.PixelRGBA8 24 31 124 33) (JP.pixelAt out 2 1)
        )
    ,
        ( "RGBA8 / zero axes preserve the other dimension"
        , forM_ [(0, 0), (0, 3), (5, 0)] $ \(w, h) -> do
            let img = fromRGBA8 (JP.generateImage (\_ _ -> error "empty sampler") w h)
                out = toRGBA8 img
            expect (h, w) (I.height img, I.width img)
            forM_ (I.channels img) $ expect (M.Shape (h, w)) . M.shape
            expect (w, h) (JP.imageWidth out, JP.imageHeight out)
        )
    ,
        ( "RGBA8 / packed and planar round trips"
        , do
            checkPixels ((toRGBA8 . fromRGBA8) packed)
            planar >>= checkPlanes . (fromRGBA8 . toRGBA8)
        )
    ]

checkFile :: FilePath -> IO ()
checkFile path = do
    raw <- JP.readPng path >>= either fail pure
    case raw of
        JP.ImageRGBA8 img -> checkPixels img
        _ -> fail "expected an RGBA8 PNG"

ioTests :: [(String, IO ())]
ioTests =
    [
        ( "readRGBA8 / detect PNG by content"
        , withImageFile "image.bin" $ \path -> do
            JP.writePng path packed
            readRGBA8 path >>= either fail checkPlanes
        )
    , ("readRGBA8 / missing file", withImageFile "missing.png" $ \path -> removeFile path >> readRGBA8 path >>= reject)
    , ("readRGBA8 / corrupt data", withImageFile "bad.png" $ \path -> writeFile path "bad" >> readRGBA8 path >>= reject)
    ,
        ( "readRGBA8 / reject RGB instead of synthesizing alpha"
        , withImageFile "rgb.png" $ \path -> do
            JP.writePng path (JP.generateImage (\_ _ -> JP.PixelRGB8 3 4 5) 1 1)
            readRGBA8 path >>= reject
        )
    ,
        ( "writePngRGBA8 / preserve hidden RGB and alpha through PNG readback"
        , withImageFile "image.png" $ \path -> do
            planar >>= writePngRGBA8 path
            checkFile path
            readRGBA8 path >>= either fail checkPlanes
        )
    ,
        ( "writePngRGBA8 / reject empty axes before replacing the file"
        , withImageFile "keep.png" $ \path -> do
            JP.writePng path packed
            forM_ [(0, 3), (2, 0), (0, 0)] $ \(h, w) -> do
                p <- require (M.fromList h w [] :: Maybe (M.Matrix Word8))
                img <- require (I.fromChannels (WithAlpha (RGB p p p) p))
                result <- tryIOError (writePngRGBA8 path img)
                case result of
                    Left _ -> checkFile path
                    Right () -> fail "empty image accepted"
        )
    ]
