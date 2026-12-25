module ImageIOSpec (tests, withImageFile) where

import qualified Codec.Picture as JP
import Control.Exception (bracket, finally)
import Control.Monad (forM_, unless, when)
import Data.Color (RGB (..))
import qualified Data.Image as I
import qualified Data.Matrix as M
import Data.Word (Word8)
import IO.IO (readRGB8, writePngRGB8)
import System.Directory (getTemporaryDirectory, removeFile)
import System.FilePath ((</>))
import System.IO (hClose, openBinaryTempFile)
import System.IO.Error (catchIOError, isDoesNotExistError, tryIOError)

expect :: (Eq a, Show a) => a -> a -> IO ()
expect expected actual =
    unless (expected == actual) $
        fail ("expected " ++ show expected ++ ", got " ++ show actual)

-- Close the handle before the codec opens the same path. The missing-file
-- test removes the file early. Other cleanup failures should be reported.
withImageFile :: String -> (FilePath -> IO ()) -> IO ()
withImageFile template action = do
    dir <- getTemporaryDirectory
    bracket (openBinaryTempFile dir template) cleanup $ \(path, handle) ->
        hClose handle >> action path
  where
    cleanup (path, handle) = hClose handle `finally` removeIfPresent path
    removeIfPresent path = catchIOError (removeFile path) $ \err ->
        unless (isDoesNotExistError err) (ioError err)

-- Odd width also exercises BMP row padding. No project codec is used here.
packed :: JP.Image JP.PixelRGB8
packed = JP.generateImage pixel 3 2
  where
    pixel x y = JP.PixelRGB8 n (100 + n) (255 - n)
      where
        n = fromIntegral (10 * y + x)

checkRead :: FilePath -> IO ()
checkRead path = do
    img <- readRGB8 path >>= either fail pure
    expect (2, 3) (I.height img, I.width img)
    expect
        (RGB [0, 1, 2, 10, 11, 12] [100, 101, 102, 110, 111, 112] [255, 254, 253, 245, 244, 243])
        (fmap M.toList (I.channels img))

expectReadFailure :: FilePath -> IO ()
expectReadFailure path = do
    result <- readRGB8 path
    case result of
        Left msg -> when (null msg) (fail "empty error message")
        Right _ -> fail "unexpected RGB8 image"

-- A PNG-specific decoder checks the file format independently of readRGB8.
checkPng :: FilePath -> JP.Image JP.PixelRGB8 -> IO ()
checkPng path expected = do
    decoded <- JP.readPng path >>= either fail pure
    case decoded of
        JP.ImageRGB8 img -> do
            let w = JP.imageWidth expected
                h = JP.imageHeight expected
            expect (w, h) (JP.imageWidth img, JP.imageHeight img)
            forM_ [(x, y) | y <- [0 .. h - 1], x <- [0 .. w - 1]] $ \(x, y) ->
                expect (JP.pixelAt expected x y) (JP.pixelAt img x y)
        _ -> fail "expected an 8-bit RGB PNG"

tests :: [(String, IO ())]
tests =
    [
        ( "readRGB8 / PNG preserves dimensions and all three planes"
        , withImageFile "watermark.png" $ \path -> JP.writePng path packed >> checkRead path
        )
    ,
        ( "readRGB8 / detects RGB8 BMP by content without a format extension"
        , withImageFile "watermark.bin" $ \path -> JP.writeBitmap path packed >> checkRead path
        )
    ,
        ( "readRGB8 / missing file returns Left"
        , withImageFile "watermark.png" $ \path -> removeFile path >> expectReadFailure path
        )
    ,
        ( "readRGB8 / invalid image data returns Left"
        , withImageFile "watermark.png" $ \path -> writeFile path "invalid" >> expectReadFailure path
        )
    ,
        ( "readRGB8 / refuses to discard alpha"
        , withImageFile "watermark.png" $ \path -> do
            JP.writePng path (JP.generateImage (\_ _ -> JP.PixelRGBA8 10 20 30 0) 1 1)
            expectReadFailure path
        )
    ,
        ( "readRGB8 / refuses to truncate 16-bit samples"
        , withImageFile "watermark.png" $ \path -> do
            JP.writePng path (JP.generateImage (\_ _ -> JP.PixelRGB16 257 1023 65535) 1 1)
            expectReadFailure path
        )
    ,
        ( "readRGB8 / reports grayscale input as unsupported"
        , withImageFile "watermark.png" $ \path -> do
            JP.writePng path (JP.generateImage (\_ _ -> 128 :: Word8) 1 1)
            expectReadFailure path
        )
    ,
        ( "writePngRGB8 / writes a single pixel including 0 and 255"
        , withImageFile "watermark.png" $ \path -> do
            let img = I.generateImage 1 1 (RGB (const 0) (const 128) (const 255))
            writePngRGB8 path img
            checkPng path (JP.generateImage (\_ _ -> JP.PixelRGB8 0 128 255) 1 1)
        )
    ,
        ( "writePngRGB8 / writes only the visible part of transposed, cropped planes"
        , withImageFile "watermark.png" $ \path -> do
            let grid = M.generate 5 4 (\(M.PixelPos (i, j)) -> 10 * j + i - 11)
                crop = M.subMatrix (M.PixelPos (1, 1)) (M.Shape (2, 3)) . M.transpose
                plane f = M.mapMatrix (fromIntegral . f) grid
                planes = RGB (plane id) (plane (+ 100)) (plane (255 -))
            img <- maybe (fail "invalid crop") pure (traverse crop planes >>= I.fromChannels)
            writePngRGB8 path img
            checkPng path packed
        )
    ,
        ( "writePngRGB8 / propagates a filesystem error for a non-directory parent"
        , withImageFile "watermark.tmp" $ \file -> do
            let img = I.generateImage 1 1 (RGB (const 1) (const 2) (const 3))
            result <- tryIOError (writePngRGB8 (file </> "out.png") img)
            case result of
                Left _ -> pure ()
                Right () -> fail "write unexpectedly succeeded"
        )
    ,
        ( "writePngRGB8 / rejects empty images without damaging an existing PNG"
        , withImageFile "watermark.png" $ \path -> do
            JP.writePng path packed
            forM_ [(0, 3), (2, 0), (0, 0)] $ \(h, w) -> do
                let img = I.generateImage h w (RGB (const 0) (const 0) (const 0))
                result <- tryIOError (writePngRGB8 path img)
                case result of
                    Left _ -> checkPng path packed
                    Right () -> fail "accepted an empty PNG"
        )
    ,
        ( "RGB8 file round trip / gradient covers every byte value"
        , withImageFile "watermark.png" $ \path -> do
            let fs = RGB snd fst (uncurry (+))
                img = I.generateImage 129 256 (fmap (fromIntegral .) fs)
            writePngRGB8 path img
            out <- readRGB8 path >>= either fail pure
            expect (129, 256) (I.height out, I.width out)
            unless (fmap M.toList (I.channels img) == fmap M.toList (I.channels out)) $
                fail "gradient changed during PNG round trip"
        )
    ]
