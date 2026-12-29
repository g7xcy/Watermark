# Watermark.RedundancySpec · 分开验证表决、编码和解码

[项目首页](../../README.md) · [测试源码](../../test/Watermark/RedundancySpec.hs) · [接口约定](../modules/Watermark.Redundancy.md) · [算法推导](../algorithms/Repetition.md)

在仓库根目录运行 `--redundancy` 可覆盖本模块的 21 项测试。要排查单个函数，可以单独选择前三组之一。测试入口沿用 [Main](Main.md) 的行为，捕获每一项的异常并继续运行其余用例。

```sh
cabal test --test-options=--majority --test-show-details=direct
cabal test --test-options=--encode-repeated --test-show-details=direct
cabal test --test-options=--decode-repeated --test-show-details=direct
cabal test --test-options=--redundancy --test-show-details=direct
```

| 参数 | 检查内容 | 失败时先看哪里 |
|---|---|---|
| `--majority` | 单票、一致、少数票在两端、偶数份严格多数、平票 | `:|` 左侧的首票是否计入？过半与恰好一半是否区分？ |
| `--encode-repeated` | 完整副本的固定顺序、一份、空消息、非法份数 | 两份 `100` 应得到 `100100`。单看总长度无法发现顺序错误 |
| `--decode-repeated` | 使用手写输入检查长度、空消息、逐列纠错、平票位置和错误多数 | 先找每份宽度。不能整除时应在表决之前拒绝。平票位置从原消息的第 0 位开始数 |
| `--redundancy` | 以上三组以及长度、往返、纠错界限和整图容量示例 | 注意 `Plan` 在图像层记录总位数，重复份数需要另行保存 |

## 为什么保留手写的接收流

如果编码器和解码器都把 `100` 的两份排为 `110000`，往返测试仍可能通过。单独的编码测试固定输出顺序，解码测试直接给出 `0011`、`1111`、`1001`，可独立定位错误的一侧。若多个解码用例一起失败，先运行 `--majority`，确认首票和票差都正确。

## 从失败结果反查原因

| 输入 | 预期结果 | 检查点 |
|---|---|---|
| `decodeRepeated 0 []` | `Left (InvalidRepetitionCount 0)` | 在处理空输入和计算商余数之前先验证份数 |
| `decodeRepeated 4 []` | `Right []` | 没有消息位置，无需构造任何选票 |
| `decodeRepeated 2 [One,Zero,Zero,One,Zero]` | `Left (InvalidEncodedLength 5 2)` | 余数非零时先拒绝，不能让较短的一份被 `zipWith` 截断 |
| `decodeRepeated 1 [One,Zero,Zero]` | `Right [One,Zero,Zero]` | 其余副本为空时，仍应保留首份中的三张单票 |
| `decodeRepeated 2 [One,Zero,One,One,One,Zero]` | `Left (TiedVote 1)` | 位置 1 和 2 都平票，报告较小的位置 |
| `decodeRepeated 3 [One,Zero,Zero]` | `Right [Zero]` | 多数结果可能与原位不同，不能将解码成功当作完整性校验 |

## 三项额外检查

1. 枚举长度 0 到 5 的所有二进制消息，分别取 1 到 5 份。共 315 种组合，逐一检查编码长度与往返结果。
2. 对两种原始比特，遍历五票中最多两票错误的所有排列。每组都应恢复原始比特。
3. 将 `Frederica` 的 9 个 ASCII 字符按每字节高位在前展开，检查 800 份共 57,600 位并且可以还原。这里只检查比特流，不依赖本地图片或 GHCi 脚本。

## 在纠错界限上复核

以下为可选的 GHCi 实验，独立于上述 21 项测试。小写 `frederica` 占 72 位。16,347 份完整副本共 1,176,984 位，每个位置能容忍 8,173 张错误票。把前 8,173 份全部反转，剩下 8,174 份恰好多一票。

```haskell
import Data.Bits (testBit)
import Data.Char (ord)
import Watermark.QIM (Bit (..))
import Watermark.Redundancy
let msg = [if testBit (ord c) i then One else Zero | c <- "frederica", i <- [7,6..0]]
let r = 16347
let invert b = if b == Zero then One else Zero
Right bits <- pure (encodeRepeated r msg)
length bits                                      -- 1176984
let (bad, good) = splitAt (8173 * length msg) bits
decodeRepeated r (map invert bad ++ good) == Right msg  -- True
decodeRepeated r (bits ++ take 66 msg)           -- Left (InvalidEncodedLength 1177050 16347)
```

最后一行模拟把剩余的 66 个载荷位也交给解码器。若另外使用了这些位置，调用者需要先按记录的有效长度分离尾部。

默认 `cabal test` 未包含本组。`--watermark` 与 `--all` 都包含冗余编码测试。完整验收使用 `cabal test --test-options=--all --test-show-details=direct`。
