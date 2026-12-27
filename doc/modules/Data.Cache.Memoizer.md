# Data.Cache.Memoizer

[返回项目首页](../../README.md) · [查看源码](../../src/Data/Cache/Memoizer.hs)

`Memoizer k a` 的展开是 `(k -> a) -> k -> a`。调用者提供一个纯函数并得到另一个同类型函数。`noCache` 保持原行为，`adaptMemoizer` 让已有索引缓存支持另一种键。

## 为一类键复用计算结果

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Data.Cache.Memoizer
import Data.Cache.Vector
let encode n = if even n then Just (n `div` 2) else Nothing
let square = adaptMemoizer encode (*2) (vectorCache 3) (\n -> n*n :: Int)
map square [0,1,2,3,4,4,8]
```

得到 `[0,1,4,9,16,16,64]`。偶数 4 映射到槽 2，奇数直接交给原函数，8 的索引超出表长也能得到 64。

## 使用时要留意什么

要保证每个成功编码的键都满足 `decode i == k`，或至少让原函数在两者上返回相同结果。若两个不同位置错误地共用一个槽，水印可能读到另一块。要共享表，先绑定包装后的函数，再多次调用。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [CacheSpec](../tests/CacheSpec.md)
