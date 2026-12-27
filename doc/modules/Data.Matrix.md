# Data.Matrix

[返回项目首页](../../README.md) · [查看源码](../../src/Data/Matrix.hs)

`Matrix a` 在无装箱向量上保存逻辑视图。`Shape (h,w)` 表示行列数，`PixelPos (i,j)` 表示从零开始的行列坐标。`fromList`、`fromVector` 检查元素数，`generate` 按位置生成。

## 在转置和裁剪后定位元素

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import qualified Data.Matrix as M
let a = M.generate 2 3 (\(M.PixelPos (i,j)) -> 10*i+j :: Int)
let crop = M.subMatrix (M.PixelPos (1,0)) (M.Shape (2,2)) (M.transpose a)
fmap M.toList crop
crop >>= \m -> M.at m (M.PixelPos (1,0))
```

裁剪后按行读出 `Just [1,11,2,12]`。新视图中的 `(1,0)` 对应源矩阵中的 `(0,2)`，读到 `Just 2`。

## 使用时要留意什么

`transpose` 和 `subMatrix` 共享存储，因此小裁剪也可能让整块源数据留在内存中。矩阵允许零长度轴，安全裁剪要求两个尺寸都大于零且没有越界。`at` 会检查位置。使用 `unsafeAt`、`unsafeRow` 和 `unsafeSubMatrix` 前必须自行验证范围。

`mapMatrix` 变换样本，`mapRows` 和 `mapCols` 变换整行或整列。每次回调都要保持长度，违反约束会抛出错误。空矩阵保留原形状，跳过回调。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [DCT 基、归一化与可分离性](../algorithms/DCT.md) · [Main](../tests/Main.md) · [TransformSpec](../tests/TransformSpec.md)
