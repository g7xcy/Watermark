module CommandSpec (
    optionTests,
    syntaxTests,
    semanticTests,
    argumentTests,
    lineTests,
    frontendTests,
    planTests,
    formatTests,
    imageTests,
    embedTests,
    extractTests,
    verifyTests,
    processTests,
    tests,
) where

import Command
import Command.SemanticsSpec (semanticTests)
import Command.SyntaxSpec (optionTests, syntaxTests)
import Control.Exception (bracket_)
import Control.Monad (forM_, unless, when)
import Data.BlockView (BlockSize (..))
import Data.Color (RGB (..), WithAlpha (..))
import Data.List (isInfixOf)
import Data.Matrix (Shape (..))
import IO.Codec.JuicyPixels (fromRGB8, fromRGBA8, fromYCbCr8)
import IO.IO (Image8 (..), readRGBA8, writePngRGBA8)
import ImageIOSpec (withImageFile)
import Parser (ParseError (..), Token (..))
import System.Directory (createDirectory, doesPathExist, removeDirectoryRecursive, removeFile)
import System.Exit (ExitCode (..))
import System.FilePath ((</>))
import System.Process (readProcessWithExitCode)
import Tokenizer (tokenize)
import Watermark.Embedding (Picture, embedWith, extract)
import Watermark.Fill (fillCapacity, fullCopies, messageBitCount, tailBitCount)
import Watermark.Payload (encodeText)
import Watermark.Plan (bitCount, capacity, planWith)
import Watermark.QIM (Bit (..))
import Watermark.Support (Test, expect, step)

import qualified Codec.Picture as JP
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import qualified Data.Image as I
import qualified Data.Text as T

right :: Either String a -> IO a
right = either fail pure

reject :: Either String a -> IO ()
reject (Left msg) = when (null msg) (fail "missing diagnostic")
reject (Right _) = fail "expected rejection"

contains :: String -> String -> IO ()
contains part whole =
    unless (part `isInfixOf` whole) $
        fail ("expected " ++ show part ++ " in " ++ show whole)

sample :: T.Text
sample = T.pack "test_message"

argumentTests :: [Test]
argumentTests =
    [
        ( "command / help and invalid invocations"
        , do
            expect (Right Help) (parseCommand ["--help"])
            mapM_ (reject . parseCommand) [[], ["unknown"], ["extract"], ["embed", "a", "b.png"]]
        )
    ,
        ( "command / implicit fill, explicit fill and default plan path"
        , do
            let args = ["embed", "a.jpg", "out.png", "--text", "test_message"]
                target = Target "out.png" "out.png.plan"
                wanted = Right (Embed "a.jpg" target sample Fill)
            expect wanted (parseCommand args)
            expect wanted (parseCommand (args ++ ["--fill"]))
            expect (Right (Extract target)) (parseCommand ["extract", "out.png"])
            expect (Right (Verify target sample)) $
                parseCommand ["verify", "out.png", "--text", "test_message"]
        )
    ,
        ( "command / custom plan path, option order, spaces and Unicode"
        , do
            let target = Target "some file.png" "saved.plan"
                value = " 小龙 🐉 "
                opts = ["--plan", "saved.plan"]
            expect (Right (Embed "in.jpg" target (T.pack value) (Repeat 3))) $
                parseCommand (["embed", "in.jpg", "some file.png", "--repeat", "3", "--text", value] ++ opts)
            -- The same spelling is text in one position and a count in the other.
            expect (Right (Embed "in.jpg" target (T.pack "003") (Repeat 3))) $
                parseCommand (["embed", "in.jpg", "some file.png", "--text", "003", "--repeat", "003"] ++ opts)
            expect (Right (Extract target)) (parseCommand (["extract", "some file.png"] ++ opts))
            expect (Right (Verify target (T.pack value))) $
                parseCommand (["verify", "some file.png"] ++ opts ++ ["--text", value])
        )
    ,
        ( "command / reject duplicate, incompatible and unknown options"
        , do
            let args = ["embed", "in.png", "out.png", "--text", "x"]
            forM_
                [ ["--fill", "--repeat", "2"]
                , ["--repeat", "2", "--fill"]
                , ["--fill", "--fill"]
                , ["--text", "again"]
                , ["--repeat", "2", "--repeat", "2"]
                , ["--plan", "a", "--plan", "b"]
                , ["--plan"]
                , ["--other"]
                , ["extra"]
                ]
                (reject . parseCommand . (args ++))
            reject (parseCommand ["extract", "x", "--text", "z"])
            reject (parseCommand ["verify", "x", "--text", "z", "--fill"])
        )
    ,
        ( "command / reject empty text, invalid counts, overflow and non-PNG destinations"
        , do
            let args = ["embed", "a.jpg", "b.png", "--text"]
                tooLarge = show (toInteger (maxBound :: Int) + 1)
            forM_ ["0", "-1", "1.5", "abc", tooLarge] $ \n ->
                reject (parseCommand (args ++ ["x", "--repeat", n]))
            reject (parseCommand (args ++ [""]))
            reject (parseCommand ["verify", "b.png", "--text", ""])
            reject (parseCommand ["embed", "a.png", "b.jpg", "--text", "x"])
        )
    ,
        ( "command / argv is already split, including literal quotes and backslashes"
        , do
            let value = "a\\b 'c'  d"
                path = "images/a b.png"
                target = Target path (path ++ ".plan")
            expect (Right (Verify target (T.pack value))) $
                parseCommand ["verify", path, "--text", value]
        )
    ,
        ( "command / both input paths agree with the token entry point"
        , do
            let target = Target "a b.png" "a b.png.plan"
                wanted = Right (Verify target (T.pack "--fill"))
            expect wanted $
                parseTokens [Token "verify", Token "a b.png", Token "--text", Token "--fill"]
            expect wanted $ parseCommand ["verify", "a b.png", "--text", "--fill"]
            expect wanted $ parseCommandLine "verify 'a b.png' --text '--fill'"
            reject $ parseTokens [Token "verify", Token "a b.png", Token "--text", Token ""]
            reject $ parseTokens [Token "--help", Token "extra"]
        )
    ]

lineTests :: [Test]
lineTests =
    [
        ( "command line / silent failures get a diagnostic, messages retain their text"
        , do
            forM_ [Empty, Message ""] $ \err ->
                when (null (renderParseError err)) $ fail "missing parse diagnostic"
            forM_ ["empty", "缺少参数"] $ \msg ->
                expect msg (renderParseError (Message msg))
        )
    ,
        ( "command line / quotes, escapes and adjacent fragments form whole arguments"
        , do
            let target = Target "a b.png" "saved plan"
                wanted = Embed "in file.jpg" target (T.pack "test_message") (Repeat 3)
                prefix = " embed 'in file.jpg' a\\ b.png --plan \"saved plan\" "
            expect (Right wanted) $
                parseCommandLine (prefix ++ "--repeat 003 --text test'_message' ")
        )
    ,
        ( "command line / text that looks like an option stays text"
        , do
            let target = Target "marked.png" "marked.png.plan"
            expect (Right (Verify target (T.pack "--fill"))) $
                parseCommandLine "verify marked.png --text '--fill'"
            expect (Right (Extract target)) $ parseCommandLine "extract marked.png"
            expect (Right Help) $ parseCommandLine "  --help  "
        )
    ,
        ( "command line / render tokenizer failures before command parsing"
        , forM_ ["--help 'open", "verify a.png --text tail\\", "embed \"open"] $ \line ->
            case tokenize line of
                Left err -> do
                    let result = parseCommandLine line
                    reject result
                    expect (Left (renderParseError err)) result
                Right _ -> fail "expected tokenizer failure"
        )
    ,
        ( "command line / reject malformed syntax, conflicts and missing text"
        , forM_
            [ "   "
            , "watermark --help"
            , "--help extra"
            , "verify a.png --text ''"
            , "verify a.png --plan p"
            , "embed i o.png --text test_message --fill --repeat 2"
            , "extract a.png --plan"
            ] $
            \line -> case parseCommandLine line of
                Left msg -> do
                    when (null msg) $ fail "missing diagnostic"
                    when (isInfixOf "test_message" msg) $ fail "diagnostic exposed text"
                Right _ -> fail "expected rejection"
        )
    ]

-- The parser, validator and both entry points are pure. No image fixtures.
frontendTests :: [Test]
frontendTests =
    optionTests ++ syntaxTests ++ semanticTests ++ argumentTests ++ lineTests

-- One row of 24 blocks covers exactly the bytes of "tes".
shape :: Shape
shape = Shape (36, 96)

checkJob :: Mode -> Int -> Int -> Int -> IO ()
checkJob mode n copies extra = do
    job <- right (planText mode shape 96)
    let p = imagePlan job
        layout = bitLayout job
    s <- step 0.02
    expect (Right p) (planWith (BlockSize 4 4) s n shape)
    expect mode (jobMode job)
    expect (216, n) (capacity p, bitCount p)
    expect (n, 96) (fillCapacity layout, messageBitCount layout)
    expect (copies, extra) (fullCopies layout, tailBitCount layout)

planTests :: [Test]
planTests =
    [ ("command / fill uses all 216 carriers", checkJob Fill 216 2 24)
    ,
        ( "command / repeat uses only whole copies"
        , do
            checkJob (Repeat 1) 96 1 0
            checkJob (Repeat 2) 192 2 0
        )
    ,
        ( "command / preserve mode when both layouts exactly fill the image"
        , forM_ [Fill, Repeat 2] $ \mode -> do
            job <- right (planText mode (Shape (35, 99)) 96)
            expect mode (jobMode job)
            expect 192 (capacity (imagePlan job))
            expect 192 (bitCount (imagePlan job))
            expect 0 (tailBitCount (bitLayout job))
        )
    ,
        ( "command / reject invalid shape, length, capacity and count before overflow"
        , do
            forM_ [0, -8, 7, 224] $ \n -> reject (planText Fill shape n)
            forM_ [0, -1, 3, maxBound, maxBound `quot` 96 + 1] $ \n ->
                reject (planText (Repeat n) shape 96)
            forM_ [Shape (3, 96), Shape (-1, 96), Shape (maxBound, 3)] $ \hw ->
                reject (planText Fill hw 8)
        )
    ]

-- Handwritten records exercise the reader without calling the writer.
record :: String -> Int -> Int -> String
record mode n extra =
    unlines
        [ "watermark-v1"
        , "shape 36 96"
        , "block 4 4"
        , "step 0.02"
        , "frequency 1 1"
        , "mode " ++ mode
        , "bits " ++ show n
        , "message-bits 96"
        , "copies 2"
        , "tail-bits " ++ show extra
        ]

filled, repeated :: String
filled = record "fill" 216 24
repeated = record "repeat" 192 0

formatTests :: [Test]
formatTests =
    [
        ( "command / v1 plans contain the layout and no paths or text"
        , forM_ [(Fill, filled), (Repeat 2, repeated)] $ \(mode, golden) -> do
            job <- right (planText mode shape 96)
            expect golden (renderPlan job)
            expect (Right job) (parsePlan golden)
        )
    ,
        ( "command / a non-byte-aligned tail survives a plan round trip"
        , do
            job <- right (planText Fill (Shape (4, 872)) 96)
            expect 26 (tailBitCount (bitLayout job))
            expect (Right job) (parsePlan (renderPlan job))
        )
    ,
        ( "command / reject malformed or internally inconsistent plans"
        , do
            let rows = lines filled
                change i value = unlines (take i rows ++ [value] ++ drop (i + 1) rows)
            forM_
                [ ""
                , unlines (take 9 rows)
                , filled ++ "copies 2\n"
                , change 0 "watermark-v2"
                , change 1 "shape -1 96"
                , change 2 "block 0 4"
                , change 3 "step NaN"
                , change 4 "frequency 0 0"
                , change 5 "mode other"
                , change 6 "bits 192"
                , change 7 "message-bits 95"
                , change 8 "copies 999999999999999999999999999999999999"
                , change 9 "tail-bits 25"
                , record "repeat" 216 24
                , record "fill" 192 0
                ]
                (reject . parsePlan)
        )
    ]

imageTests :: [Test]
imageTests =
    [
        ( "command / RGB becomes opaque and RGBA keeps hidden color"
        , do
            let rgb = RGB8 (fromRGB8 (JP.generateImage (\_ _ -> JP.PixelRGB8 9 1 5) 3 2))
                rgba = RGBA8 (fromRGBA8 (JP.generateImage (\_ _ -> JP.PixelRGBA8 3 2 1 0) 3 2))
            expect (Just (WithAlpha (RGB 9 1 5) 255)) (I.pixelAt (toPicture rgb) (1, 2))
            expect (Just (WithAlpha (RGB 3 2 1) 0)) (I.pixelAt (toPicture rgba) (1, 2))
            expect Nothing (I.pixelAt (toPicture rgb) (2, 1))
        )
    ,
        ( "command / digital YCbCr uses neutral chroma 128 and the correct channel order"
        , do
            let pixel 0 _ = JP.PixelYCbCr8 80 128 128
                pixel _ _ = JP.PixelYCbCr8 76 85 255
                pic = toPicture (YCbCr8 (fromYCbCr8 (JP.generateImage pixel 2 1)))
            expect (WithAlpha (RGB 80 80 80) 255) (I.unsafePixelAt pic (0, 0))
            let WithAlpha (RGB r g b) a = I.unsafePixelAt pic (0, 1)
            expect True (r >= 253 && g <= 1 && b <= 1 && a == 255)
        )
    ]

-- A private directory for each example also covers spaces in file names.
withFiles :: (FilePath -> Target -> IO a) -> IO a
withFiles action = withImageFile "watermark-test" $ \seed -> do
    let dir = seed ++ ".dir"
        out = dir </> "marked image.png"
    bracket_ (createDirectory dir) (removeDirectoryRecursive dir) $
        action (dir </> "source.png") (Target out (out ++ ".plan"))

grey :: Picture
grey = fromRGBA8 (JP.generateImage pixel 96 36)
    where
        pixel x y = JP.PixelRGBA8 128 128 128 (fromIntegral (x + y))

noOutputs :: Target -> IO ()
noOutputs target = do
    doesPathExist (imagePath target) >>= expect False
    doesPathExist (planPath target) >>= expect False

message, complete, stream :: [Bit]
message = encodeText sample
complete = message ++ message
stream = complete ++ take 24 message

embedTests :: [Test]
embedTests =
    [
        ( "command / embed fills a new PNG, preserves alpha and leaves the original untouched"
        , withFiles $ \input target -> do
            writePngRGBA8 input grey
            original <- BS.readFile input
            embedFile input target sample Fill >>= right
            BS.readFile input >>= expect original
            readFile (planPath target) >>= expect filled
            saved <- readRGBA8 (imagePath target) >>= right
            forM_ [(y, x) | y <- [0 .. 35], x <- [0 .. 95]] $ \pos ->
                expect (alpha (I.unsafePixelAt grey pos)) (alpha (I.unsafePixelAt saved pos))
            s <- step 0.02
            p <- either (fail . show) pure (planWith (BlockSize 4 4) s 216 shape)
            expect (Right stream) (extract p saved)
        )
    ,
        ( "command / repeat reads YCbCr JPEG and honors a custom plan path"
        , withFiles $ \input target -> do
            let custom = target {planPath = input ++ ".metadata"}
                plane = JP.generateImage (\_ _ -> JP.PixelYCbCr8 128 128 128) 96 36
            BL.writeFile input (JP.encodeJpegAtQuality 95 plane)
            embedFile input custom sample (Repeat 2) >>= right
            readFile (planPath custom) >>= expect repeated
            doesPathExist (planPath target) >>= expect False
            saved <- readRGBA8 (imagePath target) >>= right
            s <- step 0.02
            p <- either (fail . show) pure (planWith (BlockSize 4 4) s 192 shape)
            expect (Right complete) (extract p saved)
        )
    ,
        ( "command / refuse collisions without truncating the original or either output"
        , withFiles $ \input target -> do
            writePngRGBA8 input grey
            original <- BS.readFile input
            let out = imagePath target
                side = planPath target
                attempt t = embedFile input t sample Fill >>= reject
            attempt (Target input side)
            attempt (Target out input)
            attempt (Target out out)
            BS.readFile input >>= expect original
            noOutputs target
            writeFile side "keep"
            attempt target
            readFile side >>= expect "keep"
            doesPathExist out >>= expect False
            removeFile side
            writeFile out "keep"
            attempt target
            readFile out >>= expect "keep"
            doesPathExist side >>= expect False
        )
    ,
        ( "command / invalid input or insufficient capacity leaves no output"
        , withFiles $ \input target -> do
            writeFile input "not an image"
            embedFile input target sample Fill >>= reject
            noOutputs target
            writePngRGBA8 input grey
            embedFile input target sample (Repeat 3) >>= reject
            noOutputs target
        )
    ]

-- Build input for the reader and verifier without using the CLI writer.
withFixture :: String -> [Bit] -> (Target -> IO a) -> IO a
withFixture metadata bits action = withFiles $ \_ target -> do
    s <- step 0.02
    (marked, _) <- either (fail . show) pure (embedWith (BlockSize 4 4) s bits grey)
    writePngRGBA8 (imagePath target) marked
    writeFile (planPath target) metadata
    action target

damage :: [Bit] -> [Bit]
damage bits = replicate 24 Zero ++ drop 24 bits

expectTie :: Either String a -> IO ()
expectTie (Left err) = contains "TiedVote 1" err
expectTie (Right _) = fail "expected a tied vote at index 1"

extractTests :: [Test]
extractTests =
    [
        ( "command / recover the text with help from a partial final copy"
        , withFixture filled (damage stream) $ \target ->
            extractFile target >>= expect (Right sample)
        )
    ,
        ( "command / report the first tie for the same damage in repeat mode"
        , withFixture repeated (damage complete) $ \target ->
            extractFile target >>= expectTie
        )
    ,
        ( "command / reject a missing plan, invalid syntax or a different image shape"
        , withFixture filled stream $ \target -> do
            let side = planPath target
            removeFile side
            extractFile target >>= reject
            writeFile side "invalid\n"
            extractFile target >>= reject
            writeFile side filled
            JP.writePng (imagePath target) (JP.generateImage (\_ _ -> JP.PixelRGB8 128 128 128) 36 96)
            extractFile target >>= reject
        )
    ,
        ( "command / reject invalid UTF-8 after a unanimous vote"
        , withFixture filled (replicate 216 One) $ \target ->
            extractFile target >>= reject
        )
    ]

verifyTests :: [Test]
verifyTests =
    [
        ( "command / distinguish 13 raw errors from zero voted errors"
        , withFixture filled (damage stream) $ \target ->
            verifyFile target sample >>= expect (Right (Verification 13 216 0 96))
        )
    ,
        ( "command / expected text differs in one bit outside the prefix"
        , withFixture filled stream $ \target -> do
            verifyFile target (T.pack "test_messagd") >>= expect (Right (Verification 2 216 1 96))
            verifyFile target (T.pack "short") >>= reject
        )
    ,
        ( "command / report ties separately from completed comparisons"
        , withFixture repeated (damage complete) $ \target ->
            verifyFile target sample >>= expectTie
        )
    ]

-- Cabal puts this package's executable on PATH via build-tool-depends.
invoke :: [String] -> IO (ExitCode, String, String)
invoke args = readProcessWithExitCode "watermark" args ""

succeeds :: [String] -> IO String
succeeds args = do
    (status, out, err) <- invoke args
    unless (status == ExitSuccess) $ fail (show args ++ " failed\n" ++ err)
    pure out

fails :: [String] -> IO ()
fails args = do
    (status, _, err) <- invoke args
    when (status == ExitSuccess || null err) $ fail ("expected diagnostic for " ++ show args)
    when ("TODO:" `isInfixOf` err) $ fail err

processTests :: [Test]
processTests =
    [
        ( "command / help lists three commands and invalid arguments fail"
        , withFiles $ \input target -> do
            usage <- succeeds ["--help"]
            mapM_ (\word -> contains word usage) ["embed", "extract", "verify", "--fill", "--repeat"]
            writePngRGBA8 input grey
            fails ["embed", input, imagePath target, "--text", "x", "--repeat", "2", "--fill"]
            noOutputs target
        )
    ,
        ( "command / separate processes recover and verify without the source PNG"
        , withFiles $ \input target -> do
            let out = imagePath target
                expected = T.unpack sample
            JP.writePng input (JP.generateImage (\_ _ -> JP.PixelRGB8 128 128 128) 96 36)
            _ <- succeeds ["embed", input, out, "--text", expected, "--fill"]
            removeFile input
            succeeds ["extract", out] >>= expect (expected ++ "\n")
            report <- succeeds ["verify", out, "--text", expected]
            contains "raw=0/216" report
            contains "voted=0/96" report
            (code, mismatch, diagnostic) <- invoke ["verify", out, "--text", "test_messagd"]
            when (code == ExitSuccess || null diagnostic) $ fail "expected a mismatch"
            contains "raw=2/216" mismatch
            contains "voted=1/96" mismatch
            removeFile (planPath target)
            fails ["extract", out]
        )
    ,
        ( "command / fresh processes handle Unicode and an explicit repeat plan"
        , withFiles $ \input target -> do
            let out = imagePath target
                side = input ++ ".custom"
                text = "水 印"
            writePngRGBA8 input grey
            _ <- succeeds ["embed", input, out, "--text", text, "--repeat", "3", "--plan", side]
            removeFile input
            succeeds ["extract", out, "--plan", side] >>= expect (text ++ "\n")
            report <- succeeds ["verify", out, "--plan", side, "--text", text]
            contains "raw=0/168" report
            contains "voted=0/56" report
        )
    ,
        ( "command / verification succeeds after correctable damage"
        , withFixture filled (damage stream) $ \target -> do
            report <- succeeds ["verify", imagePath target, "--text", T.unpack sample]
            contains "raw=13/216" report
            contains "voted=0/96" report
        )
    ]

tests :: [Test]
tests =
    frontendTests
        ++ planTests
        ++ formatTests
        ++ imageTests
        ++ embedTests
        ++ extractTests
        ++ verifyTests
        ++ processTests
