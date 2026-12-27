# Signal.Transform.Coefficient

[返回项目首页](../../README.md) · [查看源码](../../src/Signal/Transform/Coefficient.hs)

`Frequency (u,v)` 采用竖直频率在前、水平频率在后的约定。`inBounds` 检查两条轴。`coefficientAt` 从空间样本读出一个有符号系数，`modifyCoefficient` 用回调得到目标值。

## 按旧系数计算新的目标值

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Signal.Transform.Coefficient
import qualified Data.Matrix as M
let a = M.generate 8 8 (const 0.5)
let dc = Frequency (0,0)
coefficientAt dc a
modifyCoefficient dc (*0.5) a >>= coefficientAt dc
modifyCoefficient (Frequency (8,0)) id a >>= coefficientAt dc
```

结果依次约为 `Just 4`、`Just 2`、`Nothing`。这个底层接口允许修改 DC。上层水印配置为了保持均值，排除了 DC。

## 使用时要留意什么

`modifyCoefficient f g` 计算 $g(c)-c$ 作为增量。例如要直接设为 2，传 `const 2`。要在原值上加 2，传 `(+2)`。越界时 `Maybe` 短路，回调不会求值。结果仍保留有符号空间样本。

## 延伸阅读

[单个系数的投影与修改](../algorithms/Coefficient.md) · [CoefficientSpec](../tests/CoefficientSpec.md)
