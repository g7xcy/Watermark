# Signal.Transform.DCT

[返回项目首页](../../README.md) · [查看源码](../../src/Signal/Transform/DCT.hs)

`dct` 实现正交归一化的 DCT-II。`idct` 以转置矩阵完成逆变换。`dctBasis n k` 取长度为 `n` 的第 `k` 条归一化基向量，越界时返回 `Nothing`。

## 用一维余弦基分解常量信号

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Signal.Transform.DCT
import qualified Data.Vector.Unboxed as V
let x = V.replicate 4 (0.5 :: Double)
dct x
fmap V.toList (dctBasis 4 0)
V.maximum (V.map abs (V.zipWith (-) x (idct (dct x)))) < 1e-12
```

频谱约为 `[1,0,0,0]`。第 0 条基是四个 0.5，往返误差检查得到 `True`。直流系数等于均值乘以长度的平方根。

## 使用时要留意什么

空向量和单元素向量都可直接往返。当前实现逐个计算内积，时间为 $O(n^2)$，没有显式构建整个变换矩阵。浮点数得到的理论零点通常只有接近零的精度。

## 延伸阅读

[DCT 基、归一化与可分离性](../algorithms/DCT.md) · [TransformSpec](../tests/TransformSpec.md)
