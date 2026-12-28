# IO.IO

[返回项目首页](../../README.md) · [查看源码](../../src/IO/IO.hs)

`readImage8` 通过 JuicyPixels 按文件内容解码一次。它根据解码后的像素布局选择 `Image8` 的构造器，文件扩展名不参与选择。`IO.IO` 同时导出 `Image8(..)`，调用方可以直接做模式匹配。

```text
readImage8 :: FilePath -> IO (Either String Image8)
```

| 返回值 | `img` 的类型 | 保留的通道 |
|---|---|---|
| `Right (RGB8 img)` | `ImageOfMatrix RGB Word8` | R、G、B |
| `Right (RGBA8 img)` | `ImageOfMatrix RGBA Word8` | R、G、B、A，包括完全透明像素的颜色 |
| `Right (YCbCr8 img)` | `ImageOfMatrix YCbCr Word8` | 解码后的 Y、Cb、Cr 字节 |

## 在 GHCi 查看图片格式和尺寸

在仓库根目录运行 `cabal repl lib:watermark`。将 `"input.jpg"` 换成实际路径，`:{` 和 `:}` 分别单独占一行。

```haskell
import IO.IO
:t readImage8
import qualified Data.Image as I
let info name img = (name, I.width img, I.height img)
:{
let describe (RGB8 img)   = info "RGB8" img
    describe (RGBA8 img)  = info "RGBA8" img
    describe (YCbCr8 img) = info "YCbCr8" img
:}
result <- readImage8 "input.jpg"
fmap describe result
```

结果按格式、宽、高排列。例如一张宽 640、高 480 的彩色 JPEG 可能得到 `Right ("YCbCr8",640,480)`。若已知格式且希望严格校验，继续使用 `readRGB8` 或 `readRGBA8`。

路径或解码错误以 `Left` 返回。对灰度、16 位、浮点或 CMYK 等不支持的布局，错误会指出实际格式，例如 `Unsupported pixel format RGB16. Expected RGB8, RGBA8 or YCbCr8.`。

## 取出 JPEG 的亮度平面

接着使用上面的 `result`。`luma` 直接选取 Y 平面，`normalize8` 将其字节映射到 [0,1]。

```haskell
import Data.Color (luma)
import qualified Data.Matrix as M
import Image.Quantization (normalize8)
:{
let getY (YCbCr8 img) = Right (M.mapMatrix normalize8 (luma (I.channels img)))
    getY _ = Left "Expected YCbCr8"
:}
fmap M.shape (result >>= getY)
```

`M.shape` 返回的顺序为高、宽。Cb 和 Cr 的中性值为 128，不能对这两个字节直接使用 `normalize8` 得到 `Image.ColorSpace` 中的带符号色差。当前 `Watermark.Embedding` 的 `Picture` 固定为 RGBA8，只有 `RGBA8 img` 分支的 `img` 可直接传给 `embed` 或 `extract`。

## 严格读取与写出 PNG

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import IO.IO
import qualified Data.Image as I
:t readRGBA8
:t writePngRGBA8
let rgbaSize path = fmap (fmap (\img -> (I.height img,I.width img))) (readRGBA8 path)
:t rgbaSize
```

`rgbaSize` 的类型为 `FilePath -> IO (Either String (Int, Int))`。执行 `rgbaSize "input.png"` 即可检查一张 RGBA8 图。`writePngRGB8` 和 `writePngRGBA8` 将对应的非空图像写成 PNG，写出失败通过 IO 异常报告。

## 使用时要留意什么

读取和保存以像素为单位，ICC 配置等元数据不会随往返保留。空图在打开目标文件之前即被拒绝。非空图写到已有路径会覆盖文件，实验应使用独立的新路径。

## 延伸阅读

[从写入到 PNG 读回](../algorithms/RoundTrip.md) · [ImageIOSpec](../tests/ImageIOSpec.md) · [RGBASpec](../tests/RGBASpec.md)
