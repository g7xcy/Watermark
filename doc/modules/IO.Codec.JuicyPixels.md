# IO.Codec.JuicyPixels

[返回项目首页](../../README.md) · [查看源码](../../src/IO/Codec/JuicyPixels.hs)

`fromRGB8`、`fromRGBA8` 把 JuicyPixels 的像素拆成平面。`toRGB8`、`toRGBA8` 按逻辑位置重新打包。`decodeRGB8` 和 `decodeRGBA8` 在此基础上检查动态图片的实际像素格式。

## 保留解码后的颜色布局

已有 `JP.DynamicImage` 时，调用 `decodeImage8` 即可。它匹配 `JP.ImageRGB8`、`JP.ImageRGBA8` 和 `JP.ImageYCbCr8`，分别调用对应的 `from…` 函数。只有文件路径时可用 [readImage8](IO.IO.md)。

下面在 `cabal repl lib:watermark` 中构造一张两列一行的 YCbCr8 图。两个色差分量取不同值，方便检查通道顺序。

```haskell
import qualified Codec.Picture as JP
import qualified Data.Image as I
import IO.Codec.JuicyPixels (decodeImage8, fromYCbCr8)
let packed = JP.generateImage (\x _ -> JP.PixelYCbCr8 (100 + fromIntegral x) 60 180) 2 1
I.pixelAt (fromYCbCr8 packed) (0, 1)
let decoded = decodeImage8 (JP.ImageYCbCr8 packed)
case decoded of { Right (I.YCbCr8 img) -> I.pixelAt img (0, 1); _ -> Nothing }
```

两次均得到 `Just (YCbCr {luma = 101, chromaBlue = 60, chromaRed = 180})`。`fromYCbCr8` 只把解码后的交错字节拆成三个同形的矩阵。这些矩阵不保存 JPEG 文件原有的色度采样网格或量化 DCT 系数。

## 检查交错像素和独立平面之间的坐标

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import qualified Codec.Picture as JP
import IO.Codec.JuicyPixels
import qualified Data.Image as I
import Data.Color (red)
let p = JP.generateImage (\x y -> JP.PixelRGB8 (fromIntegral (10*y+x)) 0 0) 3 2
let a = fromRGB8 p
fmap red (I.pixelAt a (1,2))
JP.pixelAt (toRGB8 a) 2 1
```

两个位置读取同一个像素，红色分量均为 12。外部坐标是 `(x,y)`，内部坐标是 `(row,col)`。

## 使用时要留意什么

`decodeRGBA8` 只接受 `ImageRGBA8`。若明确希望给 RGB8 加上不透明通道，可先调用 `JP.convertRGBA8` 再用 `fromRGBA8`。如果要限制输入位深，应先匹配动态构造器。透明像素中的 RGB 字节仍随 alpha 一同保留。

## 延伸阅读

[从写入到 PNG 读回](../algorithms/RoundTrip.md) · [JuicyPixelsSpec](../tests/JuicyPixelsSpec.md) · [RGBASpec](../tests/RGBASpec.md)
