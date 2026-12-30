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

## 为什么尾部放的是前缀？

`test_message` 编成 UTF-8 后占 12 字节，共 96 位。假设图像能写 216 位，两份完整消息占去 192 位，还能写 24 位。第三份从消息开头重新写起，刚好写完 `tes`。

**`test_message | test_message | tes`**

空格和竖线只用来标出副本边界。`tes` 位于整段位流的**尾部**，内容取自原消息的**前缀**。所以 `tailBitCount` 是 24，原消息的第 0–23 位各有三票，第 24–95 位各有两票。

| 容量（位） | `fullCopies` | `tailBitCount` | 最后一整份之后写入的内容 |
|---:|---:|---:|---|
| 192 | 2 | 0 | 恰好写满 |
| 216 | 2 | 24 | `tes` |
| 218 | 2 | 26 | `tes` 加上下一个 `t`（`01110100`）的前两位 `01` |

在仓库根目录启动 `cabal repl lib:watermark`，可以直接核对末尾写入的比特。

```haskell
import qualified Data.Text as T
import Watermark.Fill
import Watermark.Payload (encodeText)
import Watermark.QIM (Bit(..))

let message = encodeText (T.pack "test_message")
let prefix = encodeText (T.pack "tes")
Right layout <- pure (planFill 216 (length message))
(fullCopies layout, tailBitCount layout) == (2, 24)
Right filled <- pure (encodeFilled layout message)
drop 192 filled == prefix
decodeFilled layout filled == Right message

Right longer <- pure (planFill 218 (length message))
Right stream <- pure (encodeFilled longer message)
drop 192 stream == prefix ++ [Zero, One]
```

## 在 GHCi 中核对平票

下面的八位样本由两份 `100` 和前缀 `10` 组成。解码示例中，第二份受损后变成了 `010`。

```haskell
import Watermark.Fill
import Watermark.QIM (Bit(..))
import Watermark.Redundancy (RedundancyError(TiedVote))

Right small <- pure (planFill 8 3)
let original = [One, Zero, Zero]
encodeFilled small original == Right [One,Zero,Zero, One,Zero,Zero, One,Zero]
let received = [One,Zero,Zero, Zero,One,Zero, One,Zero]
decodeFilled small received == Right original
let tied = [One,Zero,Zero, Zero,One,One, One,Zero]
decodeFilled small tied == Left (VotingFailed (TiedVote 2))
```

## 从图像取得容量

[Watermark.Plan](Watermark.Plan.md) 记录分块方式、图片尺寸和实际写入的位数。`FillPlan` 描述这段位流里的副本布局。先固定块尺寸和步长，用请求写入 0 位的计划查询容量，再用相同配置调用 `embedWith`。以下示例只计算布局，不会生成或修改图片。

```haskell
import Data.BlockView (BlockSize(..))
import Data.Matrix (Shape(..))
import Watermark.Fill
import Watermark.Plan (capacity, planWith)
import Watermark.QIM (mkStep)
import Watermark.Payload (encodeText)
import qualified Data.Text as T

Just s <- pure (mkStep 0.02)
Right probe <- pure (planWith (BlockSize 4 4) s 0 (Shape (5901, 3195)))
let widthBits = length (encodeText (T.pack "test_message"))
Right large <- pure (planFill (capacity probe) widthBits)
(fullCopies large, tailBitCount large) == (12260, 90)
```

这张图能写 1,177,050 位。写完 12,260 份 `test_message` 后，还能写入下一份的前 90 位，即 11 个完整字节和最后一个 `e` 的前两位。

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
