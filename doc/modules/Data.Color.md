# Data.Color

[返回项目首页](../../README.md) · [查看源码](../../src/Data/Color.hs)

`Gray`、`RGB`、`YCbCr` 描述通道布局。`WithAlpha color` 在原布局旁保存独立的 alpha，`RGBA` 就是 `WithAlpha RGB`。`splitChannels` 借助 `ColorModel` 把一个返回整像素的函数拆成同布局的投影函数。

## 把像素函数拆成各通道函数

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Data.Color
let pixel i = WithAlpha (RGB i (i+1) (i+2)) (255-i) :: RGBA Int
let getters = splitChannels pixel
fmap ($ 10) getters == pixel 10
alpha getters 10
```

第一式得到 `True`，第二式得到 `245`。投影函数在同一位置求值，可重建原像素。

## 使用时要留意什么

`fmap` 会遍历包含 alpha 在内的所有字段。只处理色彩时先取 `colorChannels`，保留 `alpha`。`YCbCr` 中的两个色差分量可以是负值。通道布局本身没有规定数值范围。

## 延伸阅读

[亮度、色差与字节舍入](../algorithms/Color.md) · [ImageSpec](../tests/ImageSpec.md) · [AlphaSpec](../tests/AlphaSpec.md)
