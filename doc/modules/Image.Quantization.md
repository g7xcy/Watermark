# Image.Quantization

[返回项目首页](../../README.md) · [查看源码](../../src/Image/Quantization.hs)

`normalize8` 把一个 `Word8` 除以 255。`quantize8` 先饱和到 $[0,1]$，再乘 255、舍入并返回字节。水印写入完成后才进行这一步。

## 区分字节舍入和 QIM 平局规则

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Image.Quantization
map quantize8 [-0.3, 0, 0.5, 1, 1.2, 0/0]
all (\b -> quantize8 (normalize8 b) == b) [0..255]
map quantize8 [0.5/255, 1.5/255, 2.5/255]
```

得到 `[0,0,128,255,255,0]`、`True`、`[0,2,2]`。第三组精确半整数走 `round` 的平局取偶规则。

## 使用时要留意什么

正无穷饱和到 255，负无穷和 NaN 得到 0。字节往返能保留全部原始码值，但新写入的细小扰动可能在舍入时消失。QIM 对格点编号采用另一套规则，恰好等距时选择较大的格点。

## 延伸阅读

[亮度、色差与字节舍入](../algorithms/Color.md) · [从陪集推导 QIM 编解码](../algorithms/QIM.md) · [QuantizationSpec](../tests/QuantizationSpec.md) · [Watermark.PngSpec](../tests/Watermark.PngSpec.md)
