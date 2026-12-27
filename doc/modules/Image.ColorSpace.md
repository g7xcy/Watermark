# Image.ColorSpace

[返回项目首页](../../README.md) · [查看源码](../../src/Image/ColorSpace.hs)

`rgbToYCbCr` 将红、绿、蓝的加权和放入 `luma`。`chromaBlue` 和 `chromaRed` 表示蓝、红相对亮度的偏差。`yCbCrToRGB` 用这两个偏差恢复颜色。

## 在 RGB 与带符号色差之间转换

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Data.Color
import Image.ColorSpace
let x = RGB 0.2 0.4 0.6 :: RGB Double
let c = rgbToYCbCr x
yCbCrToRGB (c {luma = luma c + 0.1})
grayToRGB (rgbToGray x)
```

第一行输出的 RGB 值约为 $(0.3,0.5,0.7)$。灰度往返得到三个约为 0.363 的相同分量，色差信息已经丢弃。

## 使用时要留意什么

这里的色差以零为中心。不要给两条色差预先加 128，也不要在中间步骤钳制到 $[0,1]$。变换接受小数类型，字节输入可先用 `normalize8`。透明度单独保存。

## 延伸阅读

[亮度、色差与字节舍入](../algorithms/Color.md) · [ColorSpaceSpec](../tests/ColorSpaceSpec.md)
