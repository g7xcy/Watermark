# Data.Image

[返回项目首页](../../README.md) · [查看源码](../../src/Data/Image.hs)

`ImageOf plane color a` 将一个颜色布局中的每个字段换成同形平面。`Plane` 提供尺寸与取样，`ImageOfMatrix` 固定平面为矩阵。`fromChannels` 和 `fromRGB` 检查形状，`generateImage` 按通道提供坐标函数。

`Image8` 把运行时识别的布局限定为三种。对 [readImage8](IO.IO.md) 的成功结果做模式匹配，`RGB8 img`、`RGBA8 img`、`YCbCr8 img` 分别给出相应颜色布局的 `ImageOfMatrix`，每个样本都是 `Word8`。可以在每个分支中继续使用下面的逐样本或逐像素操作。

## 在逐样本映射与逐像素映射之间选择

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import qualified Data.Image as I
import Data.Color
import Image.ColorSpace (rgbToGray)
let img = I.generateImage 2 3 (RGB (const (1 :: Double)) (const 0) (const 0))
fmap red (I.pixelAt (I.mapImage (*0.5) img) (1,2))
fmap gray (I.pixelAt (I.mapPixel rgbToGray img) (1,2))
```

分别得到 `Just 0.5` 和 `Just 0.299`。前者独立缩放每个通道，后者联合三个输入通道生成一个灰度平面。

## 使用时要留意什么

`pixelAt` 检查坐标。`subImage` 让所有平面使用同一裁剪矩形并保留各自的底层步幅。已知坐标有效时才使用对应的 `unsafe` 接口。`mapPixel` 按输出通道投影，同一输入像素的变换可能被计算多次。

## 延伸阅读

[亮度、色差与字节舍入](../algorithms/Color.md) · [分块坐标、边缘与容量](../algorithms/Geometry.md) · [ImageSpec](../tests/ImageSpec.md) · [AlphaSpec](../tests/AlphaSpec.md) · [ImageBlockSpec](../tests/ImageBlockSpec.md)
