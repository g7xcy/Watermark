# Algebra.Vector

[返回项目首页](../../README.md) · [查看源码](../../src/Algebra/Vector.hs)

`dot` 接受两个无装箱向量。长度相等时返回 `Just` 包裹的乘积之和，长度不同返回 `Nothing`。已知第二个向量的生成公式时，`dotWith` 让调用方只提供一个索引函数。

## 计算两个向量的内积

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Algebra.Vector
import qualified Data.Vector.Unboxed as V
let x = V.fromList [1,2,3 :: Int]
dot x (V.fromList [1,-2,1])
dotWith x (\i -> if i == 1 then -2 else 1)
dot x (V.take 2 x)
```

依次得到 `Just 0`、`0` 和 `Nothing`。前两次计算的都是 $1-4+3$。

## 使用时要留意什么

`dotWith` 只访问 `x` 的合法索引，空向量得到 0。生成器须对所有这些索引有定义。累加使用输入类型，`Int` 乘加可能溢出。DCT 把归一化因子放到内积之外，余弦值按索引产生。

## 延伸阅读

[DCT 基、归一化与可分离性](../algorithms/DCT.md) · [AlgebraSpec](../tests/AlgebraSpec.md)
