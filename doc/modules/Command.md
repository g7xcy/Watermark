# Command · 从参数到可执行的命令

[项目首页](../../README.md) · [分词文法](../../packages/token-parser/README.md#参数文法) · [命令用法与计划文件](Main.md) · [分组测试](../tests/CommandSpec.md)

同一条命令可以有多种写法。`Invocation` 记录写了哪些选项、出现几次、先后顺序如何。`Command` 给出应用默认值后的操作。遇到 `--fill --repeat 3`，语法树里应保留两项，语义检查才能指出冲突。

例如一行交互输入 `embed in.jpg out.png --text test_message` 经分词得到五个 `Token`。下面两种值分别给出了语法分析和语义检查的目标结果。`T.pack` 来自 `qualified Data.Text as T`。

```haskell
EmbedForm "in.jpg" "out.png" [TextOption (T.pack "test_message")]

Embed "in.jpg" (Target "out.png" "out.png.plan") (T.pack "test_message") Fill
```

## 形式文法

输入是 `[Token]`，不含程序名。每个带引号的终结符匹配一个完整词元，区分大小写。文法中的 `"--text"` 对应 `literal (Token "--text")`。`,` 表示顺序，`|` 表示选择，`[ ]` 可选，`{ }` 表示其中整个序列重复零次或多次。`? … ?` 标记对单个参数的谓词或输入边界。

```ebnf
arguments    = command, EOF ;
command      = help | embed | extract | verify ;

help         = "--help" ;
embed        = "embed", path, pngPath, embedOption, { embedOption } ;
extract      = "extract", path, [ planOption ] ;
verify       = "verify", path, verifyOption, { verifyOption } ;

embedOption  = textOption | planOption | modeOption ;
verifyOption = textOption | planOption ;
textOption   = "--text", text ;
planOption   = "--plan", path ;
modeOption   = fillOption | repeatOption ;
fillOption   = "--fill" ;
repeatOption = "--repeat", positiveInt ;

path         = ? one nonempty argument ? ;
pngPath      = ? one path ending in .png ? ;
text         = ? one nonempty argument, unchanged ? ;
positiveInt  = ? one ASCII decimal argument in [1, maxBound :: Int] ? ;
EOF          = ? end of the argument list ? ;
```

`arguments` 对应 `parseAll commandParser`。即使某个解析器能读出合法前缀，余下的参数仍能让整条命令失败。`embed` 和 `verify` 至少有一个选项，选项可以交换顺序。`extract` 只有一个可选的计划路径，第二个 `--plan` 会留下无法匹配的后缀。

### 从词元到语法树

`Token` 用一个 `String` 保存已经分好的参数内容。命令名、路径、文字和次数共用这一种词元。`TokenParser a` 是 `Parser Token a` 的类型别名。在文字位置可用 `lexeme <$> token` 取得原文，在次数位置使用 `tokenInteger` 后还要检查正数约束。`Option` 和 `Invocation` 保持原有结构，语法树无需携带词元包装。

```haskell
-- After splitting the options
[Token "--text", Token "003", Token "--repeat", Token "003"]

-- After parsing the options
[TextOption (T.pack "003"), ModeOption (Repeat 3)]
```

**参数所处的位置决定解释方式。**

- `--text 003 --repeat 003` 分别生成 `TextOption (T.pack "003")` 和 `ModeOption (Repeat 3)`。次数允许前导零，拒绝符号、空白、小数、零和溢出。
- `--text --fill` 把 `"--fill"` 当作文字。一个需要值的选项会读取紧随其后的一个参数。分词后，原文中是否加引号的信息已经丢失。`--text` 出现在末尾才是缺值。
- 空字符串不能作为文字或路径。仅含空格的非空文字合法，首尾空格原样保留。嵌入输出路径要求 `.png` 后缀。这里不访问文件系统。

## 语义识别与默认值

`validateInvocation :: Invocation -> Either String Command` 对一个语法树执行纯检查。失败时返回非空说明，成功时返回解释好的命令。后续步骤直接使用 `Target` 和 `Mode`，无需重新扫描参数。

| 输入形式 | 文字 | 计划路径 | 模式 | 结果 |
| --- | --- | --- | --- | --- |
| `HelpForm` | 无 | 无 | 无 | `Help` |
| `EmbedForm` | 恰好一次 | 至多一次 | 至多一次 | `Embed` |
| `ExtractForm` | 无 | 可选，结构里用 `Maybe FilePath` 表示 | 无 | `Extract` |
| `VerifyForm` | 恰好一次 | 至多一次 | 无 | `Verify` |

`--fill` 与 `--repeat N` 共用一个模式位置。重复给出完全相同的选项也要拒绝。只有缺省时才补入 `Fill` 或把 `.plan` 追加到成图路径末尾。显式空值不能触发默认值。

### 与属性文法的关系

可以让选项列表具有一个综合属性，记录目前为止读到的文字、计划路径和模式。每个位置只需区分“尚未出现”和“已出现并携带值”，再次写入就产生错误。在命令节点检查必填项并补默认值。对已经解析好的列表，按输入顺序做一次纯检查就能计算出这个属性。每个选项只影响一个位置，既能在发现冲突时立即失败，也无需为三组选项的每种排列增加产生式。

以下表格追踪 `embed in.jpg out.png --text test_message --fill --repeat 3` 的语义检查。即使显式 `Fill` 与默认值相同，也要记住它出现过。

| 已处理的选项 | 文字 | 计划路径 | 模式 |
| --- | --- | --- | --- |
| 尚无 | 缺省 | 缺省 | 缺省 |
| `--text test_message` | `test_message` | 缺省 | 缺省 |
| `--fill` | `test_message` | 缺省 | 显式 `Fill` |
| `--repeat 3` | 同上 | 缺省 | 冲突，拒绝 |

`Invocation` 的构造器也供 GHCi 和测试使用。直接构造的值可能跳过语法检查，所以手工传入的空路径、空文字、非法输出后缀、非正次数或 `VerifyForm` 中的模式也要拒绝。`Command` 保留了原有构造器，以上保证适用于通过检查返回的结果。

## 错误发生在哪一层

| 示例 | 首次失败的位置 | 原因 |
| --- | --- | --- |
| `verify a.png --text 'open` | 分词 | 原始文本中单引号未闭合 |
| `verify a.png --text` | 语法 | 缺少值 |
| `verify a.png --text x --fill` | 语法 | 校验命令不允许模式 |
| `embed in.jpg out.png --repeat 0` | 语法 | 次数不是正整数 |
| `embed in.jpg out.png --plan p` | 语义 | 有合法选项，缺少必需的文字 |
| `verify a.png --text x --text x` | 语义 | 重复提供文字 |
| `embed in.jpg out.png --text x --repeat 999` | 规划时才能判断容量 | 命令合法，是否放得下取决于图片尺寸 |

路径是否存在、是否会覆盖文件、计划是否与图片匹配由后续操作检查。诊断可以指出选项名和原因，避免回显原始命令或水印内容。

## 模块与输入入口

| 模块 | 负责的接口 |
| --- | --- |
| [Command.Types](../../app/cli/Command/Types.hs) | `Command`、`Target`、`Mode`，沿用原有构造器 |
| [Command.Syntax](../../app/cli/Command/Syntax.hs) | `Invocation`、`Option`，各产生式对应的解析器 |
| [Command.Semantics](../../app/cli/Command/Semantics.hs) | `validateInvocation`，只接收语法树 |
| [Command](../../app/cli/Command.hs) | 重导出主要接口，处理两种输入及诊断，衔接计划与文件操作 |

`getArgs` 给出的 `[String]` 走 `parseCommand`，由 `fromArgs` 逐项包装。每一项都是已经分好的参数，即使内部含有引号或反斜杠也应保留。原始交互文本走 `parseCommandLine`，先运行一次 `Tokenizer.tokenize`。两条路径都把 `[Token]` 交给 `parseTokens`，无需拼接或重复分词。两种入口都不含程序名。

```haskell
fromArgs           :: [String] -> [Token]
tokenize           :: String -> Either ParseError [Token]
commandParser      :: TokenParser Invocation
validateInvocation :: Invocation -> Either String Command
renderParseError   :: ParseError -> String
parseTokens        :: [Token] -> Either String Command
parseCommand       :: [String] -> Either String Command
parseCommandLine   :: String -> Either String Command
```

分词和语法分析阶段保留 `ParseError`。到 CLI 边界再用 `renderParseError` 转换错误。`Empty` 和 `Message ""` 都要产生非空的提示，其他 `Message` 原样保留。语义检查的 `Left String` 已经可以直接交给调用者。

`parseCommand` 和 `parseCommandLine` 已适配两种输入。练习从各语法规则、`validateInvocation`、`renderParseError` 与 `parseTokens` 的 `TODO` 开始。[分步测试](../tests/CommandSpec.md)可独立检查选项、完整语法、语义和两个入口，不需要准备图片。
