# CommandSpec · 从参数解析到独立进程

[项目首页](../../README.md) · [接口](../../app/cli/Command.hs) · [测试源码](../../test/CommandSpec.hs) · [命令与计划文件](../modules/Main.md)

## 从文法开始

[命令的 EBNF 和静态约束](../modules/Command.md)给出了两个独立的练习入口。[语法测试](../../test/Command/SyntaxSpec.hs)只检查参数能否形成语法树。[语义测试](../../test/Command/SemanticsSpec.hs)直接构造 `Invocation`，即使解析器没有实现也能检查默认值和冲突。两组都无需文件或图片。Cabal 会构建可执行程序，运行这些测试时不会启动它。

```sh
cabal test watermark-test --test-options=--cli-options --test-show-details=direct
cabal test watermark-test --test-options=--cli-syntax --test-show-details=direct
cabal test watermark-test --test-options=--cli-semantics --test-show-details=direct
```

在仓库根目录启动 `cabal repl exe:watermark`，实现相应函数后可以分段观察结果。

```haskell
:load app/cli/Command.hs
import Command
import Command.Syntax (modeOptionParser)
import Parser (Token (..), fromArgs, parseAll, runParser)
import qualified Data.Text as T

let opts = fromArgs ["--repeat", "003", "--text", "003"]
runParser modeOptionParser opts == Right (ModeOption (Repeat 3), [Token "--text", Token "003"])

let args = ["embed", "input.jpg", "marked.png", "--text", "test_message"]
let form = EmbedForm "input.jpg" "marked.png" [TextOption (T.pack "test_message")]
let target = Target "marked.png" "marked.png.plan"
let wanted = Embed "input.jpg" target (T.pack "test_message") Fill
parseAll commandParser (fromArgs args) == Right form
validateInvocation form == Right wanted
parseTokens (fromArgs args) == Right wanted
parseCommand args == Right wanted
parseCommandLine "embed input.jpg marked.png --text test'_message'" == Right wanted
```

在 `args` 末尾追加 `["--fill", "--repeat", "3"]` 后，语法分析应保留两个模式选项，语义检查应拒绝该组合。若语法测试失败，先检查是否过早去重。若语义测试只在指定模式为 `--repeat` 时失败，检查是否提前填入了默认的 `Fill`。

## 逐组实现

将上面命令中的组选项换成下表任一项。带 TODO 的函数被调用时会失败。汇总选项不重复计数，`--all` 已经包含 `--cli`。

| 选项 | 项数 | 主要练习 |
|---|---:|---|
| `--cli-options` | 6 | 一个选项消耗的参数、保留后缀、文字和十进制整数的边界 |
| `--cli-syntax` | 8 | 子命令、整词匹配、按位置解释词元、选项顺序和重复项 |
| `--cli-semantics` | 10 | 直接检查语法树、选项排列、默认值、冲突和手工构造的非法值 |
| `--cli-args` | 7 | `parseTokens` 与两种入口一致，已分组的参数不重复分词 |
| `--cli-line` | 5 | `renderParseError`、`parseCommandLine`、引号、转义与诊断 |
| `--cli-frontend` | 36 | 以上五组，覆盖两个纯输入入口 |
| `--cli-plan` | 4 | `planText` 区分图片容量和写入长度，处理不完整块和乘法溢出 |
| `--cli-format` | 3 | `renderPlan`、`parsePlan` 对照手写计划、非整字节前缀和损坏的记录 |
| `--cli-image` | 2 | `toPicture` 保留透明通道，正确处理数字色差 |
| `--cli-embed` | 4 | `embedFile` 写新文件、保护原图，读回检查真实像素、位流和计划 |
| `--cli-extract` | 4 | `extractFile` 恢复文字，拒绝错图、错误计划、平票和非法 UTF-8 |
| `--cli-verify` | 3 | `verifyFile` 分别统计原始误码和表决后误码，报告平票与长度错误 |
| `--cli-e2e` | 4 | `Main.main` 的进程退出码、标准输出、标准错误和跨进程恢复 |
| `--cli` | 60 | 36 项解析与检查，加上 24 项计划、图像、文件与进程测试 |

`--cli-extract` 和 `--cli-verify` 各自用库里的 `embedWith` 构造输入，配上手写的计划文件。即使 `embedFile` 未完成，也可以练习这两组。测试只在临时目录里创建样本，结束时清理。

## 跨进程验收

```sh
cabal test watermark-test --test-options=--cli-e2e --test-show-details=direct
cabal test watermark-test --test-options=--cli --test-show-details=direct
cabal test watermark-test --test-options=--all --test-show-details=direct
```

通过 `build-tool-depends` 使用这次构建的 `watermark`。每条命令都用独立进程运行。测试写出 PNG 和计划后删除临时原图，然后分别执行 `extract` 和 `verify`。无需将程序安装到系统中。

重点检查两个样本。

- `test_message` 是 96 位。216 位满载时，若第一份的前 24 位全部归零，应得到 `raw=13/216 voted=0/96`。同样的损坏若只写了两份，首个平票在索引 1。
- `水 印` 含一个 ASCII 空格，共 7 个 UTF-8 字节。写三份应比较 168 个原始比特、56 个消息比特。此例还使用自定义计划路径。
