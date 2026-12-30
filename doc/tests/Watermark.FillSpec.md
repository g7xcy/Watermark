# Watermark.FillSpec · 从容量到 PNG 读回

[项目首页](../../README.md) · [测试源码](../../test/Watermark/FillSpec.hs) · [接口与错误](../modules/Watermark.Fill.md) · [尾部选票示例](../algorithms/Fill.md)

在仓库根目录运行。一次只传一个测试选项。先检查 `planFill`，编码、解码和整图测试都需要一份有效计划。`--decode-filled` 使用手写接收流，可以独立于编码器运行。

```sh
cabal test watermark-test --test-options=--plan-fill --test-show-details=direct
cabal test watermark-test --test-options=--encode-filled --test-show-details=direct
cabal test watermark-test --test-options=--decode-filled --test-show-details=direct
cabal test watermark-test --test-options=--fill-laws --test-show-details=direct
cabal test watermark-test --test-options=--fill-e2e --test-show-details=direct
cabal test watermark-test --test-options=--fill --test-show-details=direct
```

| 测试组 | 项数 | 检查重点 |
|---|---:|---|
| `--plan-fill` | 7 | 错误优先级、整除、余数边界、原图容量和 `Int` 极值。大容量只检查元数据 |
| `--encode-filled` | 4 | 保留原消息顺序、最后一个前缀、拒绝错误的原消息长度 |
| `--decode-filled` | 9 | 独立样本覆盖解开平票、制造平票、首个平票位置、缺票列和长度校验 |
| `--fill-laws` | 2 | 774 组短消息往返，682 组整除布局与 `decodeRepeated` 的结果对照 |
| `--fill-e2e` | 1 | 用真实的 PNG 写出和重读比较两份投票与尾部参与投票 |
| `--fill` | 23 | 以上各组，亦由 `--watermark` 和 `--all` 各收录一次 |

## 怎样读失败信息

- `planFill 8 3` 应给出两份完整副本和两位前缀。容量以比特计，文本先编码再计数。
- `100 010 10` 应恢复 `100`。如果得到位置 0 平票，先检查是否丢弃了尾部。如果得到两位结果，检查不齐的最后一份是否截断了其他列。
- `100 011 10` 应在位置 2 平票。末份只有两位，不能给第三列增加一票。
- 对于同一份计划，编码输入应有 3 位，解码输入应有 8 位。`FillLengthMismatch` 的第一个参数是预期长度，第二个是实际长度。

短消息往返遍历长度 1 到 5 的所有非空位串。对每条长度为 $M$ 的消息，容量从 $M$ 到 $4M-1$。整除对照独立枚举消息长度和副本数均为 1 到 3 的所有接收位流，包含损坏后出现平票的情形。

## 用 `test_message` 检查 PNG 读回

`--fill-e2e` 只写入自动清理的临时 PNG，提取使用嵌入时返回的 `Plan`。若测试失败，可以按断言顺序核对。

1. `test_message` 占 96 位。高 36、宽 96 的灰图有 216 个 4×4 块，能写两份完整消息和 24 位前缀 `tes`。
2. 重读未擦除的 PNG 后，提取出的 216 位应与写入时完全一致。
3. 将最上方四行像素恢复为灰色后，前 24 位都应读为 `Zero`。其中原本为 `One` 的 13 位发生变化，其余位保持原值。
4. 仅用前 192 位表决，首个平票在位置 1。计入最后 24 位后，应恢复原始的 96 位，文本解码得到 `test_message`。
