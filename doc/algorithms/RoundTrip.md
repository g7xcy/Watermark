# 从写入到 PNG 读回

[返回项目首页](../../README.md) · [Watermark.Embedding](../modules/Watermark.Embedding.md) · [IO.IO](../modules/IO.IO.md) · [IO.Codec.JuicyPixels](../modules/IO.Codec.JuicyPixels.md)


一个简单的诊断是对同一张标记图读两遍。第一遍直接从内存中的 RGBA8 图像提取，第二遍先写成 PNG 再读取。两次都只把 `Plan` 和待测图传给 `extract`。原消息仅由实验代码用来计错。

## 一次真实图片实验

输入为一张 2560×1440 的 RGB8 图像，先补上不透明的 alpha。固定 8×8 块、频率 $(2,3)$。用 `01011010` 循环填满 $320\times180=57\,600$ 个完整块。每个步长都从同一张原图重新写入。

| 步长 Δ | 内存误码数 | PNG 读回误码数 | 读回误码率 | 两次提取相异位数 |
|---:|---:|---:|---:|---:|
| 0.005 | 28,751 | 28,751 | 49.915% | 0 |
| 0.010 | 17,245 | 17,245 | 29.939% | 0 |
| 0.020 | 0 | 0 | 0% | 0 |
| 0.040 | 0 | 0 | 0% | 0 |

误码率是读回错误位数除以写入总位数。最后一列直接比较两次提取的位串，比只比较错误总数更严格。这里所有错误都已出现在内存中的 RGBA8 图像上。`embedWith` 返回前已经完成颜色变换、范围钳制与字节量化。本实验无法单独归因到其中某一步。

结果只描述这一张图与这一种消息。不同图像应重新测量。保存影像不携带计划，运行结束前应自行记录参数和长度。当前接口尚未定义文件内协议。

## 在 GHCi 中复现

在仓库根目录构建库并启动 GHCi。额外加载 `directory` 是为了在退出每轮实验时删除临时文件。

```sh
cabal build lib:watermark
cabal exec -- ghci -package watermark -package JuicyPixels -package directory
```

以下代码只读输入文件。把 `input.png` 换成自己的 8 位 RGB 或 RGBA 图片。使用其他位深时要另外考虑格式转换的误差。

```haskell
import qualified Codec.Picture as JP
import qualified Data.Image as I
import IO.Codec.JuicyPixels (fromRGBA8)
import IO.IO (writePngRGBA8, readRGBA8)
import Data.BlockView (BlockSize(..))
import Watermark.Embedding
import Watermark.QIM
import Watermark.Plan (capacity)
import System.Directory (getTemporaryDirectory,removeFile)
import System.IO (openBinaryTempFile,hClose)
import Control.Exception (bracket)
src <- JP.readPng "input.png" >>= either fail pure
let original = fromRGBA8 (JP.convertRGBA8 src)
let n = (I.height original `div` 8) * (I.width original `div` 8)
let sent = take n (cycle [Zero,One,Zero,One,One,Zero,One,Zero])
let errors a b = abs (length a - length b) + length (filter id (zipWith (/=) a b))
let checked x = either (fail . show) pure x
tmp <- getTemporaryDirectory
let fresh = do { (path,h) <- openBinaryTempFile tmp "wm.png"; hClose h; pure path }
:{
let trial d = do
      s <- maybe (fail "bad step") pure (mkStep d)
      (pic,p) <- checked (embedWith (BlockSize 8 8) s sent original)
      a <- checked (extract p pic)
      saved <- bracket fresh removeFile $ \path -> do
        writePngRGBA8 path pic
        readRGBA8 path >>= either fail pure
      b <- checked (extract p saved)
      print (d, capacity p, errors sent a, errors sent b, errors a b)
:}
mapM_ trial [0.005,0.01,0.02,0.04]
```

每行依次为步长、完整块数、保存前的错误位数、读回后的错误位数、两次提取之间的不同位数。若图片任一轴小于 8，容量为零，先换一张有完整块的图片。

## 怎样解释新的结果

- 先跑 `cabal test --test-options=--roundtrip`，检查不修改系数时的颜色和分块往返。
- 若内存中已出错，先用 [QIM 判决区间](QIM.md) 对照量化前后的单个系数，再观察 RGB 是否超界。
- 若两次提取不相同，先确认读取的是本次写出的文件，并逐通道比较像素。检查两次是否使用相同的计划。
- 若读回没有错误，下一轮可以缩小步长区间或更换图像。需要测试 JPEG、缩放等处理时，每轮只改变一个因素。
