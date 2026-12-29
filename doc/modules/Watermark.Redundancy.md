# Watermark.Redundancy · 重复整条消息，按位表决

[项目首页](../../README.md) · [查看源码](../../src/Watermark/Redundancy.hs) · [算法推导](../algorithms/Repetition.md) · [测试与排错](../tests/Watermark.RedundancySpec.md)

这个模块只处理有限的 `[Bit]`。在 `embed` 或 `embedWith` 前重复消息，在 `extract` 后合并副本。三个函数都复用 [Watermark.QIM](Watermark.QIM.md) 的 `Bit`，无需图像、分块或量化步长。

## 三个接口

```haskell
majority       :: NonEmpty Bit -> Maybe Bit
encodeRepeated :: Int -> [Bit] -> Either RedundancyError [Bit]
decodeRepeated :: Int -> [Bit] -> Either RedundancyError [Bit]
```

- `majority` 接收同一位置的所有票。某种比特超过半数时返回 `Just`，平票返回 `Nothing`。`NonEmpty` 用一个必有的首元素和一个可空的尾列表表示至少一票，因此 `Nothing` 只表达平票。
- `encodeRepeated r message` 产生总共 `r` 份完整消息，保持每份内部的顺序。两份 `100` 得到 `100100`。若逐位重复就会得到 `110000`，与这里约定的布局冲突。
- `decodeRepeated r received` 按相同的份数恢复各列。只要有一列平票，就返回第一个平票位置，整条消息不作部分交付。

编码和解码的 `Int` 参数都表示**包含原件在内的总份数**。允许奇数和偶数。取 1 时两个操作都原样返回输入。份数为正时，输入 `[]` 都得到 `Right []`，没有需要表决的列。

## 错误与检查顺序

| 优先级 | 返回值 | 含义 |
|---|---|---|
| 1 | `Left (InvalidRepetitionCount r)` | 两个函数都先检查 `r > 0`，输入为空也要检查 |
| 2 | `Left (InvalidEncodedLength n r)` | 解码收到 `n` 位，无法均分成 `r` 份。禁止补零或截断 |
| 3 | `Left (TiedVote j)` | 解码在原消息从零开始的位置 `j` 首次遇到平票 |

## 从副本到选票

把 `copies` 份消息写入图片时，`encodeRepeated` 用列表的 `stimes` 顺序拼接整份消息。读回的位可能有错误，`decodeRepeated` 依赖相同的份数和未改变的位置顺序。下列类型对应实现中的局部变量。

| 名称 | 类型 | 含义 |
|---|---|---|
| `messageLength` | `Int` | 总位数除以份数所得的商，余数必须为零 |
| `firstCopy`、`remainingBits` | `[Bit]` | 第一份副本、其余尚未分组的位 |
| `remainingCopies` | `[[Bit]]` | 每项是一份完整副本，顺序与输入一致 |
| `remainingVotes` | `[[Bit]]` | 每项存放同一位置的其余选票，单份时每项均为 `[]` |
| `indexedBallots` | `[(Int, NonEmpty Bit)]` | 每项包含从零开始的位置和该处的全部选票 |

`zipWith (:|)` 将首票加入每组，使 `majority` 总能收到至少一票。`vote` 将平票转换成带位置的错误，`traverse vote` 从左到右检查，返回首个错误或一条完整消息。详见[逐步推导](../algorithms/Repetition.md)。

## 在 GHCi 中逐步验收

在仓库根目录运行 `cabal repl lib:watermark`。下面的注释给出每次调用的预期结果。

```haskell
import Data.List.NonEmpty (NonEmpty (..))
import Watermark.QIM (Bit (..))
import Watermark.Redundancy

majority (Zero :| [One, One])             -- Just One
majority (One :| [Zero])                  -- Nothing

encodeRepeated 2 [One, Zero, Zero]        -- Right [One,Zero,Zero,One,Zero,Zero]
encodeRepeated 0 []                       -- Left (InvalidRepetitionCount 0)

let copies = [[Zero,Zero,One,One], [One,One,One,One], [One,Zero,Zero,One]]
decodeRepeated 3 (concat copies)          -- Right [One,Zero,One,One]
decodeRepeated 3 [Zero]                   -- Left (InvalidEncodedLength 1 3)
decodeRepeated 2 [One,Zero,One,One,One,Zero]  -- Left (TiedVote 1)
encodeRepeated 5 [One,Zero] >>= decodeRepeated 5  -- Right [One,Zero]
```

上面的两份 `101`、`110` 在位置 1 和 2 都平票。下面把拆分后的两份放到一起，可以直接观察 `majority` 保存了什么信息。

```haskell
let ballots = zipWith (:|) [One,Zero,One] [[One],[One],[Zero]]
map majority ballots                      -- [Just One,Nothing,Nothing]
traverse majority ballots                 -- Nothing
```

`map` 保留每一项的结果，`traverse majority` 只能说明存在平票。`decodeRepeated` 在合并结果之前就为每组附上位置，因此能返回 `Left (TiedVote 1)`。

## 与图像 API 一起使用

下面的例子独立运行。16 × 24 的灰色图恰好有 6 个 8 × 8 块，可以写 3 份两位消息。各步骤在 GHCi 的 `IO` 中分别处理错误，因而可以组合错误类型不同的冗余层和图像层。

```haskell
import Data.BlockView (BlockSize (..))
import Data.Color (RGB (..), WithAlpha (..))
import qualified Data.Image as I
import Watermark.Embedding (Picture, embedWith, extract)
import Watermark.Plan (bitCount)
import Watermark.QIM (Bit (..), mkStep)
import Watermark.Redundancy

let src = I.generateImage 16 24 (WithAlpha (RGB (const 128) (const 128) (const 128)) (const 255)) :: Picture
let r = 3
s <- maybe (fail "bad step") pure (mkStep 0.04)
encoded <- either (fail . show) pure (encodeRepeated r [One,Zero])
(marked, plan) <- either (fail . show) pure (embedWith (BlockSize 8 8) s encoded src)
bitCount plan                             -- 6
received <- either (fail . show) pure (extract plan marked)
decodeRepeated r received                 -- Right [One,Zero]
```

[Plan](Watermark.Plan.md) 记录的是编码后的总位数。它无法区分 3 份两位消息和 2 份三位消息。保存计划时还要单独保存 `r`。同一个总长度可能被多个份数整除，成功解码也无法证明份数正确或图中存在水印。
