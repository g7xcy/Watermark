# watermark · 从命令行写入、提取和校验文字

[项目首页](../../README.md) · [应用接口](../../app/cli/Command.hs) · [程序入口](../../app/Main.hs) · [分步测试](../tests/CommandSpec.md)

以下是命令的目标行为。先阅读[命令的形式文法与语义检查](Command.md)，逐步完成各解析器、`validateInvocation` 和 `parseTokens`，再实现计划、文件操作和 `Main.main`。这些命令沿用库中的水印算法。

## 参数从哪里来

`getArgs` 已经给出 `[String]`，直接传给 `parseCommand`。不要把它拼回字符串再分词，否则会丢失空参数和带空格的路径。在 GHCi 等交互入口里，原始文本交给 `parseCommandLine`，由它调用一次 [`Tokenizer.tokenize`](../../packages/token-parser/README.md)。两条路径分别用 `fromArgs` 或 `tokenize` 得到 `[Token]`，共用 `parseTokens`。

`Command` 根据选项决定怎样解释参数。对于 `--text 003 --repeat 003`，消息是保留前导零的 `"003"`，重复次数是整数 `3`。`Command.Syntax` 保留每一次选项，`Command.Semantics` 检查重复与冲突并补默认值。

## 写满一张图片

在仓库根目录运行。选择一张至少有 96 个完整 4×4 块的彩色图，并给成图起一个新名字。

```sh
cabal run exe:watermark -- embed input.jpg marked.png --text test_message --fill
cabal run exe:watermark -- extract marked.png
cabal run exe:watermark -- verify marked.png --text test_message
```

第一条命令生成 `marked.png` 和 `marked.png.plan`。把两个文件一起保存。第二条命令在新进程里恢复 `test_message`，第三条命令检查恢复的比特是否符合预期。两者都不读取原图。原消息的长度保存在计划里，**文字本身不写入计划**。

如果需要将提取结果重定向到文件，可以先构建，再直接运行 `cabal list-bin exe:watermark` 打印的可执行文件，避免混入 Cabal 的构建日志。

## 只写指定份数

```sh
cabal run exe:watermark -- embed input.jpg twice.png --repeat 2 --text "test_message" --plan two.plan
cabal run exe:watermark -- extract twice.png --plan two.plan
cabal run exe:watermark -- verify twice.png --plan two.plan --text "test_message"
```

`--repeat 2` 共写两份，包含第一份，共 192 位。多余的块不参与投票。使用 `--plan` 指定其他位置时，后续读回也要指定该文件。

## 参数约定

```text
watermark --help
watermark embed INPUT OUTPUT.png --text TEXT [--fill | --repeat N] [--plan FILE]
watermark extract IMAGE [--plan FILE]
watermark verify IMAGE --text TEXT [--plan FILE]
```

- 子命令和位置参数在前，后面的选项可以交换顺序。文本和含空格的路径各作为一个参数传入。只接受非空文本，保留首尾空格，按 UTF-8 编码。
- `--fill` 是默认值。`--repeat N` 接受 `Int` 范围内的十进制正整数。两种模式互斥。拒绝重复选项、未知选项、缺少的值和额外的位置参数。
- 默认把 `.plan` 追加到成图的完整路径后面。例如 `photos/a.png` 对应 `photos/a.png.plan`。
- `--help` 输出三条子命令及模式选项并成功退出。参数不合法、文件读写失败、计划不一致、无法解码或校验不符时以非零状态退出，并在标准错误流中给出原因。
- `extract` 成功时只向标准输出写恢复的文字和一个换行。`verify` 成功时输出误码统计。不要把原文带进计划或错误提示。

## 两种计划各自负责什么？

`JobPlan` 只在可执行程序内部使用。`planText` 接收模式、图像尺寸 `Shape (高, 宽)` 和原文的**比特数**。文本的位数必须为正且能被 8 整除。通过 [Watermark.Plan](Watermark.Plan.md) 和 [Watermark.Fill](Watermark.Fill.md) 已有的构造函数建立计划。

| 字段 | 含义 |
|---|---|
| `jobMode` | 保留调用者选择的 `Fill` 或 `Repeat n`，即使两种布局恰好相同 |
| `imagePlan` | 原图尺寸、块参数、可用容量和实际写入位数，供 `extract` 使用 |
| `bitLayout` | 实际位流中的原消息长度、完整份数和尾部长度，供表决使用 |

用 `test_message` 作为例子。12 个字节占 96 位。高 36、宽 96 的图像共有 9×24 个块，每个完整块可写一位。

| 模式 | 可用容量 | 实际写入 | 完整份数 | 前缀长度 |
|---|---:|---:|---:|---:|
| `Fill` | 216 | 216 | 2 | 24 |
| `Repeat 2` | 216 | 192 | 2 | 0 |

在两种模式下，`bitCount (imagePlan job)` 都等于 `fillCapacity (bitLayout job)`。只有满载或整份刚好放满时，它们才等于图像容量。写入 0 位的探测计划只能用来查询容量。保存前要核对实际嵌入返回的 `Plan`。

固定份数时先确认能容纳这么多份，再在 `Int` 内相乘。过大的数字、放不下一整份或不合法的尺寸都要返回 `Left`，避免溢出、截断或提前构造巨大的列表。

## 计划文件 v1

`renderPlan` 按下面的顺序写出十行 ASCII 文本，字段之间使用一个空格，末行也有换行。这个例子对应上表中的满载布局。

```text
watermark-v1
shape 36 96
block 4 4
step 0.02
frequency 1 1
mode fill
bits 216
message-bits 96
copies 2
tail-bits 24
```

固定两份时，三个字段分别变成 `mode repeat`、`bits 192` 和 `tail-bits 0`。`copies` 始终记录完整份数。`tail-bits` 可以落在字节中间，例如容量为 218 时，尾部是 `tes` 及下一个 `t` 的前两位，共 26 位。

v1 使用 4×4 的完整块、步长 0.02 和频率 (1, 1)。保留这些参数，便于以后改变默认值时仍能解释旧文件。`parsePlan` 要检查版本、字段、数值范围和参数，通过 `planText` 重新核对各长度与份数。拒绝缺项、重复项、未知项以及相互矛盾的记录。读回图片时还要核对高和宽，即使块总数没变也要核对。

## 图像与文件

- `toPicture` 对接 [readImage8](IO.IO.md) 和 [Picture](Watermark.Embedding.md)。RGBA8 保留四个通道，包括完全透明处的 RGB。RGB8 补不透明的 alpha。
- YCbCr8 的数字色差以 128 为中性值。留意 [Image.ColorSpace](Image.ColorSpace.md) 的色差是有符号的。转换时在有符号或浮点类型中处理偏移，最后量化为 RGB8 并补 alpha。
- `embedFile` 另存 RGBA8 PNG。嵌入前检查输入、成图和计划路径，拒绝已有目标或路径冲突，包括两个输出指向同一位置。底层 PNG 写入函数允许覆盖，保护原图是命令层的职责。
- 拒绝损坏的输入、不可写路径和容量不足。失败时保留原有文件，清理本次创建的临时文件。输出 PNG 不保证保留源文件的 ICC、EXIF 等元数据。
- `extractFile` 和 `verifyFile` 只依赖 `Target` 指定的文件。可预期的 I/O、格式和解码错误都应返回含非空说明的 `Left`，由 `main` 决定退出状态。

## 校验结果怎么读？

对于 216 位满载示例，把成图最上面四行像素恢复成均匀灰色。前 24 位变成零，其中 13 位与原位流不同。尾部前缀提供的额外选票足以恢复原文。

```text
raw=13/216 voted=0/96
```

`raw` 统计提取位流与按同一布局编码的预期位流之间的差异。`voted` 统计表决结果与原消息比特之间的差异。两个分母都是位数。`verifyFile` 在完成比较后返回 `Right Verification`，由入口判断是否匹配。

| 情形 | 命令行为 |
|---|---|
| `votedErrors == 0` | 输出统计，成功退出，即使存在原始误码 |
| `votedErrors > 0` | 输出统计，并向标准错误流报告不匹配，非零退出 |
| 预期文本位数不同 | 无法逐位比较，报告长度错误，非零退出 |
| 出现平票 | 报告从零开始的首个 `TiedVote i`，非零退出 |

校验只能说明两段比特在此次表决后是否相等。计划不含身份认证信息，无法证明图片归属。
