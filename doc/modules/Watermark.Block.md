# Watermark.Block

[返回项目首页](../../README.md) · [查看源码](../../src/Watermark/Block.hs)

`mkBlockConfig` 把块高宽、步长、AC 位置组合成读写双方共享的参数。`carrierSize`、`blockStep` 和 `blockFrequency` 可分别查看这三项。`embedBlock` 接收空间域亮度，返回同形的空间域亮度。

## 在完整亮度块中读写一位

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Data.BlockView (BlockSize(..))
import qualified Data.Matrix as M
import Signal.Transform.Coefficient (Frequency(..))
import Watermark.Block
import Watermark.QIM
cfg <- maybe (fail "bad config") pure (mkStep 0.04 >>= \s -> mkBlockConfig (BlockSize 8 8) s (Frequency (2,3)))
let a = M.generate 8 8 (const 0.5)
embedBlock cfg One a >>= extractBlock cfg
extractBlock cfg (M.generate 4 16 (const 0.5))
```

得到 `Just One` 和 `Nothing`。即便面积相等、频率也合法，形状不同的块仍会被拒绝。

## 使用时要留意什么

配置拒绝 DC、越界频率、无效尺寸和面积溢出。单轴为零的 AC 如 `(0,3)` 仍可用。部分应用 `embedBit s bit` 得到 `Double -> Double`，恰好满足修改回调。提取时用 `fmap (extractBit s)` 处理 `Maybe Double`，让读取失败保留为 `Nothing`。

## 延伸阅读

[单个系数的投影与修改](../algorithms/Coefficient.md) · [从陪集推导 QIM 编解码](../algorithms/QIM.md) · [Watermark.BlockSpec](../tests/Watermark.BlockSpec.md)
