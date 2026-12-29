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

## 用 `at` 描述转置

对一个高 $h$、宽 $w$ 的矩阵 `a`，转置后形状为 $(w,h)$。任意坐标都满足下面的读数关系。越界时两边都返回 `Nothing`。其中 `a` 和模块别名 `M` 沿用前一个示例。

```haskell
let sameAt i j = M.at (M.transpose a) (M.PixelPos (j,i)) == M.at a (M.PixelPos (i,j))
sameAt 1 2 && sameAt 2 1                       -- True
```

`at` 给出坐标的读数，`shape` 给出坐标的范围。内部的 `transposeView` 交换行列数，把原来的下标映射 `ix` 改为 `ix . swap`。因此可以在原向量上读取转置视图，无需搬动元素。连续两次交换后，形状和所有位置的读数都恢复原样。

在 GHCi 中可以检查非方阵和空矩阵。

```haskell
import qualified Data.Matrix as M
let a = M.generate 2 3 (\(M.PixelPos (i,j)) -> 10*i+j :: Int)
let t = M.transpose a
M.shape t                                      -- Shape (3,2)
M.at t (M.PixelPos (2,1))                      -- Just 12
M.at a (M.PixelPos (1,2))                      -- Just 12
let empty = M.fromList 2 0 ([] :: [Int])
fmap (M.shape . M.transpose) empty             -- Just (Shape (0,2))
fmap (M.shape . M.transpose . M.transpose) empty  -- Just (Shape (2,0))
```

### 两层容器也能交换吗？

把一个有限矩形看成从行、列下标对到元素的函数，交换坐标就定义了转置。若要把结果装回具体的两层容器，从 `f (g a)` 得到 `g (f a)`，还要能按目标长度和顺序构造两层容器。`generate` 展示了按位置构造的思路，采样函数只会收到合法坐标。

例如，三条等长的非空行可以用 `[NonEmpty a]` 存储。交换两轴后，`NonEmpty [a]` 的外层按原列排列，每一列包含三个元素。用有序列表或装箱 `Vector` 也能描述相同的矩形。`NonEmpty` 只保证对应的一轴非空，不能单独保证各行等长。链表按位置查找还要走过前缀，逐行同步遍历通常更合适。

空轴说明了单靠取值的局限。`[[],[]]` 是 $2\times0$，转置成普通嵌套列表只剩 `[]`，无法从中恢复有两列。`Shape` 会保留 $0\times2$。因此要让两次转置可逆，需要保留两个轴的范围，并且结果容器要能表示交换后的形状。

## 使用时要留意什么

`transpose` 和 `subMatrix` 共享存储，因此小裁剪也可能让整块源数据留在内存中。矩阵允许零长度轴，安全裁剪要求两个尺寸都大于零且没有越界。`at` 会检查位置。使用 `unsafeAt`、`unsafeRow` 和 `unsafeSubMatrix` 前必须自行验证范围。

`mapMatrix` 变换样本，`mapRows` 和 `mapCols` 变换整行或整列。每次回调都要保持长度，违反约束会抛出错误。空矩阵保留原形状，跳过回调。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [DCT 基、归一化与可分离性](../algorithms/DCT.md) · [Main](../tests/Main.md) · [TransformSpec](../tests/TransformSpec.md)
