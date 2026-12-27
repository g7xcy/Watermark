# Watermark · 从透明通道到分块 DCT

本轮的目标是把 RGBA 图像的亮度按 8 × 8 分块，做一次正变换和逆变换，再拼回去。暂时不改动任何频率系数。最后把 RGB 量化回字节，检查所有像素的四个通道能否原样恢复，包括完全透明的像素。

## 从一组测试开始

在仓库根目录运行下列命令。第一条只检查已有功能，第二条只运行第一组练习。

```sh
cabal test --test-options=--baseline --test-show-details=direct
cabal test --test-options=--alpha --test-show-details=direct
```

把第二条命令的 `--alpha` 换成下表的其他参数即可切换练习。每次传一个参数。用 `--views` 可单独检查矩阵视图及行列映射。

| 参数 | 模块或场景 | 测试数 | 重点 |
| --- | --- | ---: | --- |
| `--alpha` | `Data.Color` | 6 | 任意颜色模型加上 alpha 后仍能重建 |
| `--rgba-codec` | `IO.Codec.JuicyPixels` | 7 | 分平面与交错存储互转 |
| `--rgba-io` | `IO.IO` | 6 | 文件格式、读写错误、保护已有文件 |
| `--quantization` | `Image.Quantization` | 5 | 256 个字节值、舍入与边界 |
| `--dct` | `Signal.Transform.DCT` | 7 | 一维参考系数、能量与往返 |
| `--dct2` | `Signal.Transform.DCT2D` | 10 | 频率轴、矩形块与矩阵视图 |
| `--roundtrip` | `RoundTripSpec` | 2 | 合成图像的内存往返 |

`--next` 运行上表全部 43 项。直接运行 `cabal test` 会同时运行基础测试和上表中的测试。

## 1　让 WithAlpha 也能拆通道

```haskell
instance (ColorModel color) => ColorModel (WithAlpha color) where
    channelSelectors :: WithAlpha color (WithAlpha color a -> a)
```

`RGBA` 是 `WithAlpha RGB` 的类型别名。实例写在 `WithAlpha color` 上，灰度和 YCbCr 也能复用它。读签名时可以先把最外层看成一个装着函数的像素。每个函数都接收**整个带透明度的像素**，只返回一个字段。原有颜色通道的次序不变，alpha 在最后。样本类型 `a` 可以是字符，也可以是一整张矩阵。

启动 `cabal repl lib:watermark`，用公开的 `splitChannels id` 检查投影。以下两个表达式都应返回 `True`。

```haskell
import Data.Color
let px = WithAlpha (RGB 'r' 'g' 'b') 'a'
fmap ($ px) (splitChannels id) == px
sequenceA (splitChannels id) px == px
```

再把样本换成矩阵。此时 `splitChannels channels` 里的每个函数都从一张完整图像中取出一个通道平面，正好可以交给已有的 `reassembleImage` 使用。

## 2　转换 RGBA8 的存储布局

```haskell
decodeRGBA8 :: JP.DynamicImage -> Either String (ImageOfMatrix RGBA Word8)
fromRGBA8 :: JP.Image JP.PixelRGBA8 -> ImageOfMatrix RGBA Word8
toRGBA8 :: ImageOfMatrix RGBA Word8 -> JP.Image JP.PixelRGBA8
```

这里 `JP` 指 `Codec.Picture`。只有 `decodeRGBA8` 需要判断动态格式。它只接受 `JP.ImageRGBA8`，其他格式返回带非空说明的 `Left`。另外两个函数已经从类型得知像素格式。

- JuicyPixels 用 `(x, y)`，图像平面用 `(row, col) = (y, x)`。例如宽 3、高 2 的图像，右下角在平面中是 `(1, 2)`。
- 四个通道分别保留原始字节。`PixelRGBA8 1 11 21 0` 往返后仍要保留前三个值，不做预乘。
- 不同平面可能来自不同的裁剪或转置视图。按各自的逻辑坐标读取。
- 内存中允许空轴。例如高 0、宽 7，转换后宽仍为 7。

## 3　读写 RGBA8 文件

```haskell
readRGBA8 :: FilePath -> IO (Either String (ImageOfMatrix RGBA Word8))
writePngRGBA8 :: FilePath -> ImageOfMatrix RGBA Word8 -> IO ()
```

读取时按文件内容识别格式。文件缺失、数据损坏、像素格式不符都返回带非空说明的 `Left`。写入时生成 RGBA8 PNG，若任一轴为空，必须在打开目标文件前抛出 I/O 异常，保留已有文件。成功写入只保证尺寸和像素值，原图的元数据不在约定内。

文件测试使用临时路径。读测试由 JuicyPixels 独立生成输入，写测试也直接用它检查输出，避免读写两边相同的通道错误互相抵消。

## 4　约定字节和浮点数的边界

```haskell
normalize8 :: Word8 -> Double
quantize8 :: Double -> Word8
```

`normalize8` 把 0 到 255 等距映射到闭区间 `[0,1]`。`quantize8` 将越界值限制到端点，再取最近的字节。缩放后恰在两个整数中间时取偶数。这里约定 NaN 和负无穷得到 0，正无穷得到 255。

| 输入 | 期望结果 |
| --- | ---: |
| `quantize8 (2.5 / 255)` | 2 |
| `quantize8 0.5` | 128 |
| `quantize8 (normalize8 199)` | 199 |

对每个 `Word8` 都要求 `quantize8 (normalize8 x) == x`。现有 `Image.ColorSpace` 中的 Cb、Cr 带符号，负数有意义。先恢复 RGB，再量化。alpha 在本次实验中始终保留为字节。

## 5　一维 DCT

```haskell
dct, idct :: V.Vector Double -> V.Vector Double
```

`V` 指 `Data.Vector.Unboxed`。正向采用正交归一化的 DCT-II，逆向采用相应的 DCT-III。下标从 0 开始，归一化系数见 `Signal.Transform.DCT` 的 Haddock。两者都保留长度，空向量返回空向量，单元素保持原样。变换本身不做平移、补齐、截断或量化。

在 GHCi 中可以先看直流分量，再看非恒定信号。

```haskell
import qualified Data.Vector.Unboxed as V
import Signal.Transform.DCT
dct (V.replicate 4 3)
dct (V.fromList [1, 2, 3, 4])
```

第一组应接近 `[6, 0, 0, 0]`，第二组应接近 `[5, -2.230442497387663, 0, -0.1585126677811072]`。正向和逆向分别对照固定参考值。浮点测试容许的绝对误差为 `1e-10 * max 1 (abs expected)`。

## 6　二维 DCT

```haskell
dct2, idct2 :: Matrix Double -> Matrix Double
```

结果保留输入的逻辑形状，`(u, v)` 分别代表竖直频率和水平频率。`(0, 0)` 是直流分量。一块全为 0.5 的 8 × 8 矩阵，直流分量应为 4，其余系数接近 0。矩形、单行、单列、空轴和转置后的裁剪视图都要保留自身的形状。逆变换允许产生负数和大于 1 的值。

### 为什么能分两次做一维变换？

设亮度矩阵 `A` 的形状为高 `h`、宽 `w`。把一行写成行向量 `xᵀ`，对一维公式 `X = C_w x` 两边转置，就得到 `Xᵀ = xᵀ C_wᵀ`。矩阵右乘时，输出的第 i 行只依赖输入的第 i 行，因此可以对每一行独立应用这个等式。

| 操作 | 固定的索引 | 变换长度 | 矩阵形式 |
| --- | --- | --- | --- |
| `mapRows dct A` | 行 | 宽 w | `A C_wᵀ` |
| `mapCols dct B` | 列 | 高 h | `C_h B` |

组合后得到 `F = C_h A C_wᵀ`。逆变换同样先做行、再做列，结果为 `A = C_hᵀ F C_w`。两次变换作用在不同的轴上，结合律保证了在精确算术下交换顺序仍然等价。

### 视图与长度约束

`mapRows` 按逻辑坐标提取每一行。比如将两行三列的矩阵 `[[1,2,3],[4,5,6]]` 转置后，第一行是 `[1,4]`。直接切分底层存储会读成 `[1,2]`。拼接处理结果时需要重建行主序索引，因为原视图的偏移和步长只适用于旧存储。`mapCols` 用两次视图转置复用这套逻辑。

回调必须保持每个向量的长度。即使两行从各 2 个元素分别变成 1 个和 3 个，整体长度没变，行边界也已经错位。实现会在拼接前逐个检查，长度不符时抛出错误。任一轴为零时直接保留形状，不调用回调。

如果正逆往返通过，矩形脉冲用例却失败，先检查两根频率轴的顺序和归一化。只靠往返很难发现两边同时交换了坐标的情况。

## 最后一次检查

`--roundtrip` 在内存中生成两张 RGBA 图。只对亮度 Y 做分块变换，Cb、Cr 和 alpha 原样保留。尺寸均按高 × 宽书写。

- 16 × 24 分成 6 个完整块。
- 9 × 13 分成 8 × 8、8 × 5、1 × 8、1 × 5 四个块。边缘使用实际尺寸。

拼回图像后按字节比较四个平面。这个测试覆盖颜色转换、量化、分块和变换，PNG 读写由 `--rgba-io` 单独检查。运行 `cabal test --test-show-details=direct`，确认所有组能一起通过。

## 整图实验 · 给一个频率系数加上固定值

在仓库根目录运行 `cabal repl lib:watermark`。脚本读取 `~/Desktop/test/test.png`，输入格式为 RGBA8。加载时只读图，执行保存命令才写文件。同名输出会被覆盖。

```haskell
:script repl/WholeDCT.ghci
save "bands" (add (20,0) strength)
save "negative" (add (20,0) (-strength))
```

`save` 和 `saveAll` 默认调用 `coefficientShift`，用两个归一化余弦向量直接计算每个位置的亮度改变量。保持 Cb、Cr 不变时，RGB 三个通道都加上相同的亮度增量，再量化回字节。透明度保持原值。输出名为 `dct-名称.png`，位于输入图所在目录。

对于空间域矩阵 `a`，直接调用 `addCoefficient (u,v) delta a`。它返回 `Maybe (Matrix Double)`，结果仍在空间域。坐标依次为竖直和水平频率。空矩阵或频率越界会得到 `Nothing`。

令 `E` 仅在目标频率取 1，其他位置为 0。由线性性可知

```text
IDCT(DCT(A) + delta * E) = A + delta * IDCT(E)
```

只需按行、列分别预计算余弦值，时间为 O(hw)，除输出外使用 O(h+w) 空间。浮点舍入可能使两种路径在量化边界处相差一个字节。

`saveFull "check" (addFull (20,0) strength)` 提供完整变换参考，建议只用小图验证。需要读取原始系数的滤波操作仍可用 `saveFull`。例如把系数乘以 2 时，增量等于原系数，不能直接套用一个预设的固定增量。
