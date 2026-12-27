# Image.Block

[返回项目首页](../../README.md) · [查看源码](../../src/Image/Block.hs)

`splitImage` 在所有颜色平面上应用同一组块坐标，得到图像视图的网格。`reassembleImage` 按通道投影每个块，再分别重组平面并检查共同形状。

## 按相同矩形切分并重组各通道

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Image.Block
import Data.BlockView
import Data.Color
import qualified Data.Image as I
let img = I.generateImage 5 7 (WithAlpha (Gray (const (3 :: Int))) (const 255))
let g = splitImage (BlockSize 3 4) img
let size x = (I.height x, I.width x)
fmap (\v -> size <$> blockAt v (BlockPos (1,1))) g
fmap (\x -> I.pixelAt x (4,6) == I.pixelAt img (4,6)) (g >>= reassembleImage)
```

结果为 `Right (Just (2,3))` 和 `Right True`。右下角的灰度与透明度共享同一个残块范围。

## 使用时要留意什么

传给 `reassembleImage` 的每个变换后图块必须和对应区域同形。整图着色可用本模块。只改亮度时，`Watermark.Embedding` 直接在亮度矩阵上使用 `splitBlocks`，把原色差和 alpha 留在分块操作之外。

## 延伸阅读

[分块坐标、边缘与容量](../algorithms/Geometry.md) · [ImageBlockSpec](../tests/ImageBlockSpec.md)
