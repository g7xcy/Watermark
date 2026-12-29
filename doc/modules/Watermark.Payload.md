# Watermark.Payload · 在文本、字节和比特之间转换

[项目首页](../../README.md) · [接口源码](../../src/Watermark/Payload.hs) · [位序与整图实验](../algorithms/Payload.md) · [测试与排错](../tests/Watermark.PayloadSpec.md)

水印承载的是有限的 `[Bit]`，调用方决定如何解释它。想写入任意文件片段时使用严格的 `ByteString`。写入角色名或作品名时使用严格的 `Text`，两端统一采用 UTF-8。`Bit` 沿用 [Watermark.QIM](Watermark.QIM.md) 的 `Zero` 和 `One`。

## 接口约定

```haskell
bytesToBits :: ByteString -> [Bit]
bitsToBytes :: [Bit] -> Either PayloadError ByteString
encodeText  :: Text -> [Bit]
decodeText  :: [Bit] -> Either PayloadError Text

data PayloadError
    = InvalidBitLength Int
    | InvalidUtf8
    deriving (Eq, Show)
```

每个字节恰好占八位，高位在前，字节间保持原顺序。空输入有效。输入的总位数应在 `Int` 范围内。文本保留嵌入的 NUL、组合字符和原有的 U+FEFF，编码时不自动添加字节顺序标记，不做 Unicode 规范化。

解码先检查总位数，再检查文本是否合法。`InvalidBitLength n` 里的 `n` 是**收到的总位数**。例如九个 `One` 的前八位已经能组成非法的 UTF-8 字节 `FF`，但整体仍应先返回 `Left (InvalidBitLength 9)`。

| 输入 | `bitsToBytes` | `decodeText` |
|---|---|---|
| 空位流 | `Right BS.empty` | `Right T.empty` |
| `01100001` | `Right (BS.singleton 0x61)` | `Right (T.pack "a")` |
| `11111111` | `Right (BS.singleton 0xff)` | `Left InvalidUtf8` |
| `11111111 1` | `Left (InvalidBitLength 9)` | `Left (InvalidBitLength 9)` |

## 在 GHCi 中检查

在仓库根目录运行 `cabal repl lib:watermark`，逐行执行下列示例。五个比较表达式都应得到 `True`。

```haskell
import qualified Data.ByteString as BS
import qualified Data.Text as T
import Watermark.Payload
import Watermark.QIM (Bit(..))
import Watermark.Redundancy

let raw = BS.pack [0x00, 0x82, 0xff]
bitsToBytes (bytesToBits raw) == Right raw
decodeText (replicate 8 One) == Left InvalidUtf8
decodeText (replicate 9 One) == Left (InvalidBitLength 9)

let name = T.pack "芋泥🐉"
let message = encodeText name
length message == 80
Right copies <- pure (encodeRepeated 3 message)
Right voted <- pure (decodeRepeated 3 copies)
decodeText voted == Right name
```

`芋泥🐉` 的三个字符分别占 3、3、4 个字节。向 [Watermark.Plan](Watermark.Plan.md) 报告的是重复后的 240 位。`Plan` 记录写入位数，调用方还要单独保留副本数和载荷类型。读回时先用 [Watermark.Redundancy](Watermark.Redundancy.md) 表决，成功后再解释 UTF-8，便于区分平票与文本格式错误。

成功解析 UTF-8 只能说明字节序列合法。比如 `01100010`（b）最后一位翻转后，`01100011`（c）依然合法。需要验证原文时，请另外比较期望的字节或文本。
