# Watermark.Fill · 把消息写满可用位置

[项目首页](../../README.md) · [接口源码](../../src/Watermark/Fill.hs) · [尾部如何投票](../algorithms/Fill.md) · [分步测试](../tests/Watermark.FillSpec.md)

如果要写入固定份数，使用 [Watermark.Redundancy](Watermark.Redundancy.md)。如果已知可写位数，希望用完所有位置，使用 `Watermark.Fill`。两者都按整条消息的顺序排列比特，满载时允许最后一份只写入开头的若干位。

## 接口与单位

```haskell
planFill     :: Int -> Int -> Either FillError FillPlan
encodeFilled :: FillPlan -> [Bit] -> Either FillError [Bit]
decodeFilled :: FillPlan -> [Bit] -> Either FillError [Bit]
```

`planFill capacityBits originalBits` 先传可用容量，再传**原始消息的位数**。列表须有限，位数在 `Int` 范围内。规划只处理长度，即使容量达到 `maxBound` 也不分配位流。

`FillPlan` 隐藏了构造器。四个只读函数的类型都是 `FillPlan -> Int`。

| 函数 | 含义 | `planFill 8 3` 成功时 |
|---|---|---:|
| `fillCapacity` | 编码结果和接收流应有的位数 | 8 |
| `messageBitCount` | 编码输入和表决结果应有的位数 | 3 |
| `fullCopies` | 完整份数，含原件，至少为 1 | 2 |
| `tailBitCount` | 最后一份实际写入的前缀长度，小于消息位数 | 2 |

## 在 GHCi 中核对

在仓库根目录启动 `cabal repl lib:watermark`。下面的八位样本由两份 `100` 和前缀 `10` 组成。解码示例中，第二份受损后变成了 `010`。

```haskell
import Watermark.Fill
import Watermark.QIM (Bit(..))
import Watermark.Redundancy (RedundancyError(TiedVote))

Right layout <- pure (planFill 8 3)
let original = [One, Zero, Zero]
encodeFilled layout original == Right [One,Zero,Zero, One,Zero,Zero, One,Zero]
let received = [One,Zero,Zero, Zero,One,Zero, One,Zero]
decodeFilled layout received == Right original
let tied = [One,Zero,Zero, Zero,One,One, One,Zero]
decodeFilled layout tied == Left (VotingFailed (TiedVote 2))
```

## 从图像取得容量

[Watermark.Plan](Watermark.Plan.md) 记录分块方式、图片尺寸和实际写入的位数。`FillPlan` 描述这段位流里的副本布局。先固定块尺寸和步长，用请求写入 0 位的计划查询容量，再用相同配置调用 `embedWith`。以下示例只计算布局，不会生成或修改图片。

```haskell
import Data.BlockView (BlockSize(..))
import Data.Matrix (Shape(..))
import Watermark.Plan (capacity, planWith)
import Watermark.QIM (mkStep)
import Watermark.Payload (encodeText)
import qualified Data.Text as T

Just s <- pure (mkStep 0.02)
Right probe <- pure (planWith (BlockSize 4 4) s 0 (Shape (5901, 3195)))
let message = encodeText (T.pack "frederica")
Right large <- pure (planFill (capacity probe) (length message))
(fullCopies large, tailBitCount large) == (16347, 66)
```

提取时请保留 `embedWith` 实际返回的 `Plan` 和原消息位数。`probe` 的 `bitCount` 为零，只能用来查容量。要重建满载布局，先确认实际 `Plan` 中 `bitCount` 等于 `capacity`，再用记录的写入位数和原消息位数调用 `planFill`。不要用收到的位数猜测预期容量，否则截断可能被当成另一种合法布局。

文本载荷先用 [encodeText](Watermark.Payload.md) 转为位流。提取后先 `decodeFilled`，再 `decodeText`。`FillPlan` 不保存原图或原文。只要记录了两个长度，就可以重建完整份数和尾部长度。

## 错误契约

| 顺序 | 结果 | 触发条件 |
|---|---|---|
| 规划 1 | `InvalidFillCapacity c` | 容量为负 |
| 规划 2 | `InvalidMessageLength m` | 消息位数小于或等于零，包含 `planFill 0 0` |
| 规划 3 | `MessageTooLong m c` | 一整份放不下，包含正长度消息遇到零容量 |
| 编码 | `FillLengthMismatch m actual` | 原消息位数与计划不符 |
| 解码 1 | `FillLengthMismatch c actual` | 接收流少位或多位，先报长度错误 |
| 解码 2 | `VotingFailed (TiedVote i)` | 全部选票计入后，原消息从零计数的第一个平票位置为 `i` |

长度正确只表示可以按计划分组。投票也有可能得出错误多数，解码成功不能单独证明消息的真实性。
