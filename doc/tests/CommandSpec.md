# CommandSpec · 从参数解析到独立进程

[项目首页](../../README.md) · [接口](../../app/cli/Command.hs) · [测试源码](../../test/CommandSpec.hs) · [命令与计划文件](../modules/Main.md)

## 从第一个函数开始

先在 `app/cli/Command.hs` 中完成 `parseCommand`，它只需要理解参数。字符串中的文件名无需真实存在。Cabal 会构建可执行程序，测试参数解析时不会运行 `main`。

```sh
cabal test watermark-test --test-options=--cli-args --test-show-details=direct
```

也可以在 `cabal repl exe:watermark` 中试一个例子。

```haskell
:load app/cli/Command.hs
import qualified Data.Text as T
let target = Target "marked.png" "marked.png.plan"
let args = ["embed", "input.jpg", "marked.png", "--text", "test_message"]
parseCommand args == Right (Embed "input.jpg" target (T.pack "test_message") Fill)
```

## 逐组实现

每次把上面命令中的 `--cli-args` 换成对应选项。入口已注册 29 项测试，带 TODO 的函数被调用时会失败。`--all` 也包含这些新测试。

| 选项 | 项数 | 主要练习 |
|---|---:|---|
| `--cli-args` | 5 | `parseCommand` 解析默认路径、UTF-8 文本、互斥模式和正整数 |
| `--cli-plan` | 4 | `planText` 区分图片容量和写入长度，处理不完整块和乘法溢出 |
| `--cli-format` | 3 | `renderPlan`、`parsePlan` 对照手写计划、非整字节前缀和损坏的记录 |
| `--cli-image` | 2 | `toPicture` 保留透明通道，正确处理数字色差 |
| `--cli-embed` | 4 | `embedFile` 写新文件、保护原图，读回检查真实像素、位流和计划 |
| `--cli-extract` | 4 | `extractFile` 恢复文字，拒绝错图、错误计划、平票和非法 UTF-8 |
| `--cli-verify` | 3 | `verifyFile` 分别统计原始误码和表决后误码，报告平票与长度错误 |
| `--cli-e2e` | 4 | `Main.main` 的进程退出码、标准输出、标准错误和跨进程恢复 |
| `--cli` | 29 | 以上八组各一次 |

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
