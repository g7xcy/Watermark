# token-parser

只依赖 `base` 的 Haskell 库。可在多包项目中使用，也可以把本目录单独取出构建。[Parser](src/Parser.hs) 提供通用的列表解析器。[Tokenizer](src/Tokenizer.hs) 包含三个练习，依次实现 `escaped`、`argument` 和 `tokenize`。

## 选择输入入口

| 已有输入 | 从哪里开始 | 示例 |
| --- | --- | --- |
| `getArgs` 给出的 `[String]` | `parseAll p args` | `["--text", "hello world"]` |
| 一行手写的命令文本 | `tokenize >=> parseAll p` | `"--text \"hello world\""` |
| 其他元素组成的列表 | `runParser p xs` | `runParser token [True, False]` |

`runParser` 在成功时返回值和剩余输入。`parseAll` 要求消耗全部输入。两者都使用 `ParseError`，其中 `Empty` 表示静默失败，`Message` 携带具体原因。

进入 `cabal repl lib:token-parser` 后可以先测试已有的组合子。

```haskell
import Parser
import Tokenizer
import Control.Monad ((>=>))
let count = literal "--count" *> integer
parseAll count ["--count", "003"]
-- Right 3
parseAll (literal "--text" *> token) ["--text", "003"]
-- Right "003"
```

完成分词后，`(tokenize >=> parseAll count) "--count '003'"` 也会得到 `Right 3`。分词保留 `"003"` 的拼写，调用方在需要时才将它转成整数。

## 从一个元素开始

```haskell
satisfy    :: (t -> Bool) -> Parser t t
whitespace :: TextParser Char
```

`satisfy p` 只检查当前元素。匹配时返回该元素，留下后缀。谓词不成立时返回 `Left Empty`，空输入时保留 `token` 的错误。`literal` 用 `void` 丢弃匹配到的值。

```haskell
runParser (satisfy even) [2, 3, 4]
-- Right (2,[3,4])
runParser (satisfy even) [3, 4]
-- Left Empty
runParser whitespace "\t  next"
-- Right ('\t',"  next")
```

`whitespace` 每次只读一个符合 `Data.Char.isSpace` 的字符，包括换行和全角空格。是否把它作为分隔符，由调用方根据引号和转义决定。

## 练习一 · 读一个转义字符

```haskell
escaped :: TextParser Char
```

从当前位置读一个反斜杠和紧随其后的一个字符，原样返回第二个字符。没有反斜杠就失败。只有一个反斜杠时，返回带非空说明的 `Left (Message ...)`。

下面用字符列表区分反斜杠后跟字母 `n` 和跟实际换行符的情况。在 GHCi 的字符串字面量里，需要写 `\\` 才能传入一个反斜杠。

```haskell
runParser escaped ['\\', 'n', '!']
-- Right ('n',"!")
runParser escaped ['\\', '\n', '!']
-- Right ('\n',"!")
runParser escaped "\\ next"
-- Right (' ',"next")
```

## 练习二 · 只读一个参数

```haskell
argument :: TextParser String
```

从一个词的起点读取。空输入或首字符是分隔符时失败。遇到没有被引号或反斜杠保护的空白时停下，把该空白原样留给后续解析器。一次成功至少消耗一个输入字符，即使返回的是空字符串。

```haskell
runParser argument "pre\" two\"post tail"
-- Right ("pre twopost"," tail")
runParser argument "'' rest"
-- Right (""," rest")
```

`argument` 决定何时使用 `escaped`。下表的输入均为分词器实际收到的字符。

| 输入 | 参数内容 | 原因 |
| --- | --- | --- |
| `a\ b` | `a b` | 转义后的空格留在参数内 |
| `"a\ b"` | `a b` | 双引号内仍然识别转义 |
| `'a\ b'` | `a\ b` | 单引号内保留反斜杠 |

注意回溯。对于 `word` 后面紧跟一个孤立反斜杠的输入，`escaped` 失败后，`<|>` 会让下一分支重新看到该反斜杠。普通字符分支不能把它当作普通文本接受，`argument` 也不能只返回成功的前缀 `word`。

## 练习三 · 读完整行

```haskell
tokenize :: String -> Either ParseError [String]
```

- 引号外用 `Data.Char.isSpace` 识别空白。忽略首尾和连续的分隔符。空行与纯空白行得到 `Right []`。
- 单引号和双引号保护其中的空白。去掉配对的引号，保留空参数。相邻的普通片段、单引号片段、双引号片段组成同一个参数。
- 单引号内所有其他字符按原样保留。其余位置的反斜杠让下一个字符按字面值进入当前参数。`\n` 这样的两个字符表示字母 `n`，不会生成换行。
- 未闭合的引号或末尾孤立的反斜杠，返回带非空说明的 `Left (Message ...)`。即使前面已有完整参数，仍要报告错误。注意 `many` 可能在子解析器失败时留下后缀。
- 保留选项名、数字拼写和第一个参数。无需执行命令，也不展开变量、通配符、管道或注释。

## 词法与类型

`literal` 匹配一个指定元素并返回 `()`。可用 `(<$)` 把它映射为调用方的构造器，用 `(<$>)` 转换一个解析成功的值。命令名称、关键字和领域类型放在使用这个库的模块中。

参数分词会去掉引号。若一种语言需要把源代码 `42` 和 `"42"` 区分成整数字面量和字符串字面量，应在保留引号信息的阶段直接使用 `TextParser` 构建该语言的词法分析器。随后可用 `Parser Token a` 处理带类型的词元。

## 构建和测试

```sh
cabal build lib:token-parser
cabal test token-parser-test --test-options=--parser --test-show-details=direct
cabal test token-parser-test --test-options=--tokenizer-escaped --test-show-details=direct
cabal test token-parser-test --test-options=--tokenizer-argument --test-show-details=direct
cabal test token-parser-test --test-options=--tokenizer-line --test-show-details=direct
```

[ParserSpec](test/ParserSpec.hs) 的 `--parser` 共 41 项。可用 `--parser-satisfy` 和 `--parser-whitespace` 单独运行 4 项谓词测试和 3 项空白测试。其余分组为 `--parser-core`、`--parser-instances`、`--parser-errors`、`--parser-choice`、`--parser-integer`、`--parser-complete`。

[TokenizerSpec](test/TokenizerSpec.hs) 的 `--tokenizer` 包含 6 项转义测试、8 项参数测试和 7 项整行测试。每组都可单独运行，未实现的函数会报告 `TODO`。`cabal test token-parser-test` 默认运行全部 62 项，也可以显式指定 `--test-options=--all`。
