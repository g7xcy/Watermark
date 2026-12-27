# Signal.Transform.DCT2D

[返回项目首页](../../README.md) · [查看源码](../../src/Signal/Transform/DCT2D.hs)

`dct2` 先按行再按列做正变换，`idct2` 用两轮一维逆变换还原。已知要给某个系数加多少时，`addCoefficient` 直接返回空间域矩阵。

## 选择完整变换或已知增量

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Signal.Transform.DCT2D
import qualified Data.Matrix as M
let a = M.generate 6 10 (const 0.5)
let out = addCoefficient (2,3) 0.125 a
out >>= \z -> M.at (dct2 z) (M.PixelPos (2,3))
fmap M.shape (addCoefficient (6,0) 0 a)
```

得到接近 `Just 0.125` 的结果以及 `Nothing`。即使增量为零，也先检查频率。频率合法且增量为零时直接返回原矩阵。

## 使用时要留意什么

`coefficientShift shape (u,v) delta` 生成一个空间位置到改变量的函数，适合只在需要的位置求值。频率越界会得到 `Nothing`，调用返回的函数时仍要保证像素坐标在范围内。频率第一项对应高度，第二项对应宽度。

## 延伸阅读

[DCT 基、归一化与可分离性](../algorithms/DCT.md) · [单个系数的投影与修改](../algorithms/Coefficient.md) · [TransformSpec](../tests/TransformSpec.md) · [CoefficientSpec](../tests/CoefficientSpec.md)
