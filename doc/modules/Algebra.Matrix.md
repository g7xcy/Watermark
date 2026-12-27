# Algebra.Matrix

[返回项目首页](../../README.md) · [查看源码](../../src/Algebra/Matrix.hs)

Frobenius 内积把两个同形矩阵中对应位置的乘积求和。`frobenius` 检查形状，`frobeniusWith` 则按第一个矩阵的逻辑位置生成第二个矩阵的元素。

## 把矩阵投影到指定基上

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Algebra.Matrix
import qualified Data.Matrix as M
let a = M.generate 2 3 (\(M.PixelPos (i,j)) -> 3*i+j+1 :: Int)
frobenius a a
frobenius a (M.transpose a)
frobeniusWith a (\(M.PixelPos (i,j)) -> if i == j then 1 else 0)
```

结果是 `Just 91`、`Nothing`、`6`。最后一次只选出 1 和 5 两个对角元素。

## 使用时要留意什么

矩阵面积相同也可能形状不同。位置相对于当前视图，裁剪后左上角仍为 `(0,0)`。若有一条轴为空，和为 0，生成器不会被调用。单系数读取用单位增量的空间响应充当第二个输入。

## 延伸阅读

[单个系数的投影与修改](../algorithms/Coefficient.md) · [AlgebraSpec](../tests/AlgebraSpec.md) · [CoefficientSpec](../tests/CoefficientSpec.md)
