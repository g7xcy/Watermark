# Data.Cache.Vector

[返回项目首页](../../README.md) · [查看源码](../../src/Data/Cache/Vector.hs)

`vectorCache n` 为区间 `[0,n)` 准备盒装向量。`gridCache` 用行优先编号把二维网格适配到同一机制。两者都把范围之外的键交回原函数。

## 把二维块坐标映射到缓存槽

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Data.BlockView
import Data.Cache.Vector
let value (BlockPos (r,c)) = 10*r+c
let cached = gridCache (GridShape (2,3)) value
map cached [BlockPos (1,2), BlockPos (1,2), BlockPos (0,3)]
```

结果是 `[12,12,3]`。越界的 `(0,3)` 没有错误地命中 `(1,0)` 的槽。

## 使用时要留意什么

第一次命中可能分配全部槽位，槽内值按需求值。网格尺寸非正或乘积超过 `Int` 时退回原函数。只访问一次的稀疏网格未必适合整表缓存。若想缓存昂贵的变换，应在 `imapBlocks` 之后调用 `memoizeView`。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [CacheSpec](../tests/CacheSpec.md)
