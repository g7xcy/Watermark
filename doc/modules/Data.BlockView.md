# Data.BlockView

[返回项目首页](../../README.md) · [查看源码](../../src/Data/BlockView.hs)

`BlockView a` 保存原图形状、标称块尺寸、网格形状和按坐标求块的函数。`generateBlocks` 把像素原点和实际大小传给构造器。`splitBlocks` 专门为矩阵建立共享存储的子视图。

## 找出右下角残块的实际尺寸

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Data.BlockView
import qualified Data.Matrix as M
let g = generateBlocks (BlockSize 3 4) (Shape (5,7)) (,)
fmap gridShape g
fmap (\v -> blockAt v (BlockPos (1,1))) g
let a = M.generate 5 7 (const (2 :: Int))
fmap M.toList (splitBlocks (BlockSize 3 4) a >>= reassemble) == Right (M.toList a)
```

网格有 2 行 2 列。右下块原点是 `(3,4)`，实际形状是 `(2,3)`。最后的往返比较得到 `True`。

## 使用时要留意什么

`blockAt` 对越界块返回 `Nothing`。`imapBlocks` 同时得到块位置和内容。`reassemble` 验证每块的实际形状，首个不匹配位置由 `InvalidBlockShape` 报告。`memoizeView` 适合重复访问昂贵的映射。

网格包括残块。水印容量只统计完整块，因此不能直接拿 `gridShape` 两个分量相乘。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [BlockViewSpec](../tests/BlockViewSpec.md) · [CacheSpec](../tests/CacheSpec.md)
