# IO.IO

[返回项目首页](../../README.md) · [查看源码](../../src/IO/IO.hs)

`readRGB8` 和 `readRGBA8` 按文件内容解码，并对像素格式做严格检查。`writePngRGB8` 和 `writePngRGBA8` 将非空图像写成 PNG。读取失败透过 `Either String` 报告，写出失败通过 IO 异常报告。

## 读入 PNG 并检查图像格式

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import IO.IO
import qualified Data.Image as I
:t readRGBA8
:t writePngRGBA8
let describe path = fmap (fmap (\img -> (I.height img,I.width img))) (readRGBA8 path)
:t describe
```

`describe` 的类型为 `FilePath -> IO (Either String (Int, Int))`。执行 `describe "input.png"` 即可检查一张 RGBA8 图。遇到 RGB8 输入可改用 `readRGB8`。

## 使用时要留意什么

读取和保存以像素为单位，ICC 配置等元数据不会随往返保留。空图在打开目标文件之前即被拒绝。非空图写到已有路径会覆盖文件，实验应使用独立的新路径。

## 延伸阅读

[从写入到 PNG 读回](../algorithms/RoundTrip.md) · [ImageIOSpec](../tests/ImageIOSpec.md) · [RGBASpec](../tests/RGBASpec.md)
