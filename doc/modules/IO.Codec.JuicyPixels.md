# IO.Codec.JuicyPixels

[返回项目首页](../../README.md) · [查看源码](../../src/IO/Codec/JuicyPixels.hs)

`fromRGB8`、`fromRGBA8` 把 JuicyPixels 的像素拆成平面。`toRGB8`、`toRGBA8` 按逻辑位置重新打包。`decodeRGB8` 和 `decodeRGBA8` 在此基础上检查动态图片的实际像素格式。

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
