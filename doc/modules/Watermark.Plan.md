# Watermark.Plan

[返回项目首页](../../README.md) · [查看源码](../../src/Watermark/Plan.hs)

`planWith` 指定块尺寸和步长，`planFor` 接受含频率的自定义配置，`planAuto` 按 16、8、4 的边长顺序选择第一个能容纳消息的方案。输入长度都以位为单位。

## 为消息长度选择分块与步长

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Watermark.Plan
import Watermark.Block (carrierSize)
import Data.Matrix (Shape(..))
let choose n = planAuto n (Shape (19,26))
let summary p = (carrierSize (planConfig p), bitCount p, capacity p)
map (fmap summary . choose) [1,6,7,25]
```

前三个消息分别选 16×16、8×8、4×4，容量为 1、6、24 位。最后得到 `Left (InsufficientCapacity 25 24)`，没有静默截断。

## 使用时要留意什么

`planShape` 和 `planConfig` 记录图像、分块与量化参数。`bitCount` 是本次实际位数，`capacity` 是上限。计划中没有原消息。`planFor` 可构造自定义频率的计划，当前整图写入入口只公开自动模式及指定尺寸和步长的模式。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [步长、失真与自动选参](../algorithms/Planning.md) · [Watermark.PlanSpec](../tests/Watermark.PlanSpec.md)
