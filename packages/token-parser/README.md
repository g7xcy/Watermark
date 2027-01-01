# token-parser

这个 Haskell 包只依赖 `base`。可以随 Watermark 构建，也可以在独立目录中构建。

| 模块 | 职责 |
| --- | --- |
| [Parser](src/Parser.hs) | 运行解析器，匹配指定元素，检查输入边界，解析整数参数 |
| [Tokenizer](src/Tokenizer.hs) | 将原始命令文本分成参数，处理引号、转义和分隔符 |
| [Parser.Token](src/Parser/Token.hs) | 内部模块，定义 `Token` 和 `fromArgs`，由 `Parser` 和 `Tokenizer` 重导出 |
| [Parser.Combinator](src/Parser/Combinator.hs) | 内部模块，定义 `between`、`manyTill` 和 `someTill`，统一从 `Parser` 导入 |

`Tokenizer` 仍然重导出 `manyTill`。预读 `lookAhead` 需要恢复输入，和 `runParser` 一起放在 `Parser` 中。

## 选择输入入口

`Token` 只表示已经分好的一个参数。`lexeme` 是这个参数的文字。分词时已处理用于分组的引号和转义，保留文字中的空格、前导零和显式空参数。

```haskell
newtype Token = Token {lexeme :: String}
    deriving (Eq, Show)

type TokenParser = Parser Token

fromArgs :: [String] -> [Token]
tokenize :: String -> Either ParseError [Token]
```

| 已有输入 | 从哪里开始 | 说明 |
| --- | --- | --- |
| `getArgs` 给出的 `[String]` | `parseAll p . fromArgs` | 每项只包装一次，保留其中的引号和反斜杠 |
| 一行手写的命令文本 | `tokenize >=> parseAll p` | 先按下方文法拆分，得到相同类型的词元流 |
| 已有 `[Token]` | `parseAll p` | 直接运行 `p :: TokenParser a` |
| 其他元素组成的列表 | `runParser p xs` | 例如 `runParser token [True, False]` |

`runParser` 在成功时返回值和剩余输入。`parseAll` 要求消耗全部输入。两者都使用 `ParseError`，其中 `Empty` 表示静默失败，`Message` 携带具体原因。

在仓库根目录启动 `cabal repl lib:token-parser`。大写的 `Token` 是类型名和构造器，小写的 `token` 仍是读取一个任意元素的解析器。

```haskell
import Parser
import Tokenizer
import Control.Monad ((>=>))

let text = literal (Token "--text") *> (lexeme <$> token)
let count = literal (Token "--count") *> tokenInteger
let pair = (,) <$> text <*> count
parseAll pair (fromArgs ["--text", "003", "--count", "003"])
-- Right ("003",3)
(tokenize >=> parseAll pair) "--text '003' --count 003"
-- Right ("003",3)
fmap (map lexeme) (tokenize "a\\ b ''")
-- Right ["a b",""]
map lexeme (fromArgs ["a\\ b", "''"])
-- ["a\\ b","''"]
```

`tokenInteger :: TokenParser Int` 与原有的 `integer :: ArgumentParser Int` 共用十进制转换和边界检查。`ArgumentParser` 仍代表 `Parser String`。两种整数解析器都允许负数，具体选项的正数约束由调用方检查。

迁移已有代码时，`tokenize` 的成功值现在是 `[Token]`。如果调用者仍需要 `[String]`，可以用 `fmap (map lexeme) . tokenize`。`argument` 与 `fragment` 仍返回字符串，整行解析器在每个完整参数的边界构造一次 `Token`。

## 参数文法

下面的 EBNF 描述传给 `tokenize` 的字符。花括号表示整个括号内的序列重复零次或多次。引号表示终结符。反斜杠用字符名表示，避免和 Haskell 字符串字面量的转义混淆。

```ebnf
line             = spaces, [ argument, { gap, argument }, spaces ], EOF ;
spaces           = { whitespace } ;
gap              = whitespace, spaces ;
argument         = fragment, { fragment } ;
fragment         = plainChar | escaped | singleQuoted | doubleQuoted ;
singleQuoted     = "'", { singleQuotedChar }, "'" ;
doubleQuoted     = '"', { doubleQuotedChar }, '"' ;
doubleQuotedChar = escaped | doublePlainChar ;
escaped          = backslash, character ;
```

| 名称 | 接受的字符 |
| --- | --- |
| `whitespace` | 满足 `Data.Char.isSpace` 的一个字符 |
| `plainChar` | 除空白、单引号、双引号和反斜杠以外的字符 |
| `singleQuotedChar` | 除单引号以外的字符 |
| `doublePlainChar` | 除双引号和反斜杠以外的字符 |
| `backslash` | 反斜杠 U+005C |
| `character` | 任意一个字符，包括反斜杠本身 |
| `EOF` | 输入末尾，不消耗字符 |

方括号表示可选。两个参数间的 `gap` 至少包含一个空白。比如 `a"b"c` 只有一个参数 `abc`。如果在文法里写成 `{ argument, spaces }` 又没有限制参数的结束位置，空的 `spaces` 也会允许把它拆成三个参数。

实现中由 `argumentEnd` 保证边界。解析完至少一个片段后，只能在输入末尾或下一个未受保护的空白前停止。`lookAhead` 保留这个分隔符，由 `line` 中的 `spaces` 消费。

四种片段的首字符集合互不相交。比如遇到双引号时，只有 `doubleQuoted` 能继续读取片段内容。即使缺少闭引号，其他分支也只会检查开头，不会反复解析引号内的文本。当前文法的分词时间随输入长度线性增长。

```haskell
fmap (map lexeme) (tokenize "a\"b\"c")
-- Right ["abc"]
fmap (map lexeme) (tokenize "  abc' de'\"f\"  ''  ")
-- Right ["abc def",""]
tokenize "   "
-- Right []
```

单独的 `''` 消耗两个引号并产生一个空参数。只有空白的输入没有参数。重复的每一轮都必须能推进输入，因此可以重复 `argument <* spaces`，不要重复可能在原地成功的 `spaces`。

## 终止条件与回溯

| 组合子 | 在本包的 `Parser` 实例上的行为 |
| --- | --- |
| `lookAhead p` | 成功时保留结果和完整输入，失败时保留原始错误 |
| `manyTill p end` | 先试 `end`。成功时丢弃它的值，保留它的输入消耗。否则读取一个 `p` 再继续 |
| `someTill p end` | 先读取一次 `p`，然后使用 `manyTill p end` |

`many whitespace` 在遇到非空白时正常停止。引号、参数和整行都有明确的终止条件。例如在双引号内遇到孤立反斜杠时，`many` 可能把失败当作结束，随后匹配闭引号只得到 `Left Empty`。使用 `manyTill` 可以保留转义失败的诊断。

整行使用 `spaces *> manyTill (Token <$> argument <* spaces) eof`。例如 `ok 'open` 中的第二个参数缺少闭合引号。只有 `eof` 成功才允许结束整行，所以 `tokenize` 会保留该参数的错误。普通的 `many` 在参数失败时可以直接结束，再由 `eof` 拒绝残余输入，原来的错误消息就丢失了。

```haskell
runParser (manyTill token (literal '!')) "ab!cd"
-- Right ("ab","cd")
runParser (manyTill token (lookAhead (literal '!'))) "ab!cd"
-- Right ("ab","!cd")
```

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

## 读一个转义字符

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

## 只读一个参数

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

## 读完整行

```haskell
tokenize :: String -> Either ParseError [Token]
```

- 引号外用 `Data.Char.isSpace` 识别空白。忽略首尾和连续的分隔符。空行与纯空白行得到 `Right []`。
- 单引号和双引号保护其中的空白。去掉配对的引号，保留空参数。相邻的普通片段、单引号片段、双引号片段组成同一个参数。
- 单引号内所有其他字符按原样保留。其余位置的反斜杠让下一个字符按字面值进入当前参数。`\n` 这样的两个字符表示字母 `n`，不会生成换行。
- 未闭合的引号或末尾孤立的反斜杠，返回带非空说明的 `Left (Message ...)`。即使前面已有完整参数，仍要报告错误。注意 `many` 可能在子解析器失败时留下后缀。
- 保留选项名、数字拼写和第一个参数。无需执行命令，也不展开变量、通配符、管道或注释。

## 词法与类型

`literal` 匹配一个指定元素并返回 `()`。可用 `(<$)` 把它映射为调用方的构造器，用 `(<$>)` 转换一个解析成功的值。命令名称、关键字和领域类型放在使用这个库的模块中。

参数分词会去掉引号。若一种语言需要把源代码 `42` 和 `"42"` 区分成整数字面量和字符串字面量，应在保留引号信息的阶段直接使用 `TextParser` 构建该语言的词法分析器。例如另外定义 `LanguageToken`，随后用 `Parser LanguageToken a` 处理这类词元。

## 构建和测试

在仓库根目录执行下面的命令。

```sh
cabal build lib:token-parser
cabal test token-parser-test --test-show-details=direct
cabal test token-parser-test --test-options=--tokens --test-show-details=direct
cabal test token-parser-test --test-options=--parser-combinators --test-show-details=direct
cabal test token-parser-test --test-options=--tokenizer-line --test-show-details=direct
```

不传选项或传 `--all` 时运行全部测试。每次只选一组，完整分组见[测试入口](test/Main.hs)。

| 测试模块 | 选项 | 范围 |
| --- | --- | --- |
| [ParserSpec](test/ParserSpec.hs) | `--parser` | 基础操作、实例、错误、组合子、整数与完整输入 |
| ParserSpec | `--parser-combinators` | 定界、预读、终止符优先级、部分匹配回溯与首项匹配 |
| [TokenSpec](test/TokenSpec.hs) | `--tokens` | 包装参数、整词匹配、相同词元的不同解释、整数边界与回溯 |
| [TokenizerSpec](test/TokenizerSpec.hs) | `--tokenizer-whitespace` | 消费一个空白字符，兼容旧选项 `--parser-whitespace` |
| TokenizerSpec | `--tokenizer-escaped` | 一次转义、保留后缀与孤立反斜杠 |
| TokenizerSpec | `--tokenizer-argument` | 片段拼接、空参数、边界与错误诊断 |
| TokenizerSpec | `--tokenizer-line` | 空白、整行失败与后续参数解析 |
| TokenizerSpec | `--tokenizer` | 上述四组分词测试 |
