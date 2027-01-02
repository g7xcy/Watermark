# Watermark.Embedding

[返回项目首页](../../README.md) · [查看源码](../../src/Watermark/Embedding.hs)

`Picture` 是四平面 RGBA8 图像。`embed` 接受有限比特列表和图像，`embedWith` 额外接受块尺寸和步长。写入成功得到新图和 `Plan`。`extract` 依靠计划与待测图恢复比特。

## 在内存中完成整图写入和盲提取

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Watermark.Embedding
import Watermark.QIM
import Data.Color
import qualified Data.Image as I
let src = I.generateImage 19 26 (WithAlpha (RGB (const 128) (const 128) (const 128)) (const 255)) :: Picture
let bits = [Zero,One,One,Zero,Zero,One]
let result = embed bits src
result >>= \(out,p) -> extract p out
```

得到 `Right [Zero,One,One,Zero,Zero,One]`。这张图的 8×8 完整块恰好够用。可把 `bits` 换成 25 位，观察 `PlanningFailed`。

## 使用时要留意什么

只修改亮度平面中前若干个完整块，按块行优先编号。空消息直接返回原图。提取端先检查图像形状，尺寸错误得到 `ShapeMismatch`。其余失败包括 `GridError`、`RejectedBlock` 和 `ChannelMismatch`。保存 PNG 时需要另外保留计划。[命令行练习](Main.md)约定了计划文件格式，重复编码与表决由上层处理。图像中没有内嵌头或身份认证信息。

## 延伸阅读

[从写入到 PNG 读回](../algorithms/RoundTrip.md) · [步长、失真与自动选参](../algorithms/Planning.md) · [Watermark.PngSpec](../tests/Watermark.PngSpec.md) · [Watermark.PlanSpec](../tests/Watermark.PlanSpec.md)
