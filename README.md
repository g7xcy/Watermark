# Watermark

一个用 Haskell 编写的图像数字水印实验库。每个完整的亮度块用一个非直流 DCT 系数携带一位。写入返回标记图和 `Plan`，提取时需要该计划与尺寸匹配的图片，无须访问原图。当前版本没有在文件中嵌入长度、参数或身份校验信息。

## 命令行练习

[`token-parser`](packages/token-parser/README.md) 是独立的本地 Cabal 包。`fromArgs` 将已有参数逐项包装为 `Token`，`Tokenizer.tokenize` 按[参数文法](packages/token-parser/README.md#参数文法)处理整行文本。两路输入都交给同一个 `TokenParser`。可执行程序和命令测试依赖这个包，图像水印库不依赖它。

[命令文法与语义检查](doc/modules/Command.md)定义如何把词元读成 `Invocation`，再检查选项并构造 `Command`。从[分组测试](doc/tests/CommandSpec.md)的 `--cli-options` 开始，或用 `--cli-semantics` 单独练习语义检查。`--cli-frontend` 合并所有无需图片的命令解析测试。

[命令接口与计划文件](doc/modules/Main.md)说明了如何将成图和恢复所需的参数分开保存。练习保留了函数体 TODO。完成解析、计划、文件操作和程序入口后，可以运行下面三条命令。

```sh
cabal run exe:watermark -- embed input.jpg marked.png --text test_message --fill
cabal run exe:watermark -- extract marked.png
cabal run exe:watermark -- verify marked.png --text test_message
```

保留 `marked.png` 和 `marked.png.plan` 即可跨进程读回。`--fill` 使用全部完整块，`--repeat N` 写指定份数，两者互斥。

## 在 GHCi 中先跑一次往返

在仓库根目录启动 `cabal repl lib:watermark`，逐行执行下面的例子。它在内存里构造一张高 19、宽 26 的灰色 RGBA8 图，写入 6 位，再从返回的图像中读取。

```haskell
import Data.Color
import Data.Word (Word8)
import qualified Data.Image as I
import Watermark.QIM
import Watermark.Plan
import Watermark.Embedding
let grey = const (128 :: Word8)
let src = I.generateImage 19 26 (WithAlpha (RGB grey grey grey) (const 255)) :: Picture
let bits = [Zero,One,One,Zero,Zero,One]
let result = embed bits src
fmap (capacity . snd) result
result >>= \(marked,p) -> extract p marked
```

第一项返回 `Right 6`，第二项返回 `Right [Zero,One,One,Zero,Zero,One]`。若在列表后再加一位，自动方案将改用更小的块。用 `fmap snd result` 查看实际参数。

- 拿到图片但还不知道像素格式时，可用 [readImage8](doc/modules/IO.IO.md) 自动识别 RGB8、RGBA8 或 YCbCr8。它保留解码后的通道。当前 `embed` 和 `extract` 接收 RGBA8。
- 想直接处理图片，可读 [PNG 写入与读回实验](doc/algorithms/RoundTrip.md)。
- 想指定块尺寸和步长，可读 [Watermark.Embedding](doc/modules/Watermark.Embedding.md) 和 [Watermark.Plan](doc/modules/Watermark.Plan.md)。
- 想观察字节舍入，可在 GHCi 中运行 [Image.Quantization](doc/modules/Image.Quantization.md) 的示例。

## 算法推导

| 问题 | 推导 |
|---|---|
| 为什么整张图有 12 块却只能写 6 位？ | [分块坐标、边缘与容量](doc/algorithms/Geometry.md) |
| 保持色差不变时，RGB 怎样变化？ | [亮度、色差与字节舍入](doc/algorithms/Color.md) |
| 为什么直流项的归一化因子不同？ | [DCT 基、归一化与可分离性](doc/algorithms/DCT.md) |
| 如何跳过完整频谱，只修改一个系数？ | [单个系数的投影与修改](doc/algorithms/Coefficient.md) |
| 为什么先减去位值、除以 2，再加半格？ | [从陪集推导 QIM 编解码](doc/algorithms/QIM.md) |
| 写完最后一整份消息，余下的位还能投票吗？ | [满载布局与尾部表决](doc/algorithms/Fill.md) |
| 一条 UTF-8 消息占多少块？ | [字节位序与三份水印的覆盖范围](doc/algorithms/Payload.md) |
| 每份副本都有误码，怎样恢复完整消息？ | [重复编码与按位多数表决](doc/algorithms/Repetition.md) |
| 为什么三档预设的步长随边长增长？ | [步长、失真与自动选参](doc/algorithms/Planning.md) |
| 误码发生在字节量化阶段还是 PNG 读回阶段？ | [从写入到 PNG 读回](doc/algorithms/RoundTrip.md) |

## 持续集成

[Watermark CI](.github/workflows/ci.yml) 在 Ubuntu 上使用 GHC 9.10.3 和 Cabal 3.16.1.0 构建全部组件。运行完整测试：

```sh
cabal test all --keep-going --test-options=--all --test-show-details=direct
```

单独运行[合成图测试](test/Watermark/PipelineSpec.hs)时，用 `cabal test watermark-test --test-options=--regression`，将 `--regression` 换成下表中的选项即可。

| 选项 | 检查内容 |
|---|---|
| `--regression` | 固定 README 的六位示例，检查超过容量时的错误值 |
| `--e2e` | 从源 PNG 读取、嵌入、另存、重读、提取并核对像素。Plan 保留在内存中 |
| `--cli-e2e` | 分别启动写入、提取和校验进程，使用成图和落盘的计划 |
| `--distortion` | 在无裁切溢出的灰图上亮度平移 ±16 后要求零误码。裁去底部一行后要求报告准确的尺寸不匹配 |

JPEG 质量 95、85、70 的测试使用同一张 64×64 合成灰图和 64 位消息。摘要中的 BER 分数为错误位数 / 总位数。压缩前要求零误码，压缩后要求能解码且位数正确，逐档报告误码率，不设鲁棒性合格线。单张灰图的结果不能代表插画。工作流不上传图片。

## 模块索引

位置一律从零开始。图像位置依次为行和列，尺寸依次为高和宽，频率依次为竖直和水平。各页含可单独运行的示例、边界条件和源码链接。

| 范围 | 模块 | 用途 |
|---|---|---|
| 水印与容量 | [Watermark.Embedding](doc/modules/Watermark.Embedding.md) | 在内存中完成整图写入和盲提取 |
|  | [Watermark.Plan](doc/modules/Watermark.Plan.md) | 为消息长度选择分块与步长 |
|  | [Watermark.Block](doc/modules/Watermark.Block.md) | 在完整亮度块中读写一位 |
|  | [Watermark.QIM](doc/modules/Watermark.QIM.md) | 写入一个比特并验证读取结果 |
|  | [Watermark.Fill](doc/modules/Watermark.Fill.md) | 用完整副本与消息前缀写满可用位置，按实际票数恢复原消息 |
|  | [Watermark.Payload](doc/modules/Watermark.Payload.md) | 在二进制、UTF-8 文本与高位在前的位流之间转换 |
|  | [Watermark.Redundancy](doc/modules/Watermark.Redundancy.md) | 重复整条消息，按原消息位置表决 |
| 变换与内积 | [Signal.Transform.Coefficient](doc/modules/Signal.Transform.Coefficient.md) | 按旧系数计算新的目标值 |
|  | [Signal.Transform.DCT2D](doc/modules/Signal.Transform.DCT2D.md) | 选择完整变换或已知增量 |
|  | [Signal.Transform.DCT](doc/modules/Signal.Transform.DCT.md) | 用一维余弦基分解常量信号 |
|  | [Algebra.Matrix](doc/modules/Algebra.Matrix.md) | 把矩阵投影到指定基上 |
|  | [Algebra.Vector](doc/modules/Algebra.Vector.md) | 计算两个向量的内积 |
| 图像、颜色与文件 | [Data.Image](doc/modules/Data.Image.md) | 在逐样本映射与逐像素映射之间选择 |
|  | [Data.Color](doc/modules/Data.Color.md) | 把像素函数拆成各通道函数 |
|  | [Image.Block](doc/modules/Image.Block.md) | 按相同矩形切分并重组各通道 |
|  | [Image.ColorSpace](doc/modules/Image.ColorSpace.md) | 在 RGB 与带符号色差之间转换 |
|  | [Image.Quantization](doc/modules/Image.Quantization.md) | 区分字节舍入和 QIM 平局规则 |
|  | [IO.IO](doc/modules/IO.IO.md) | 自动识别三种 8 位彩色布局，读写 RGB8 和 RGBA8 PNG |
|  | [IO.Codec.JuicyPixels](doc/modules/IO.Codec.JuicyPixels.md) | 检查交错像素和独立平面之间的坐标 |
| 矩阵、视图与缓存 | [Data.Matrix](doc/modules/Data.Matrix.md) | 在转置和裁剪后定位元素 |
|  | [Data.BlockView](doc/modules/Data.BlockView.md) | 找出右下角残块的实际尺寸 |
|  | [Data.Cache.Memoizer](doc/modules/Data.Cache.Memoizer.md) | 为一类键复用计算结果 |
|  | [Data.Cache.Vector](doc/modules/Data.Cache.Vector.md) | 把二维块坐标映射到缓存槽 |
| 可执行程序 | [Command](doc/modules/Command.md) | 命令的 EBNF、选项顺序、静态约束与默认值 |
|  | [Main](doc/modules/Main.md) | 写入、提取和校验 UTF-8 文字，理解配套计划文件 |

## 构建与验证

```sh
cabal build all
cabal test token-parser-test --test-show-details=direct
cabal test all --keep-going --test-options=--all --test-show-details=direct
```

默认测试组未包含所有系数编辑、分块、PNG、冗余编码、载荷、满载和命令行测试。两个包一起验收用上面的 `cabal test all` 命令。原来的 `--parser` 和 `--parser-*` 选项已移到 `token-parser-test`，分词测试用 `--tokenizer`，词元测试用 `--tokens`。每个选项单独运行。

用 `--fill` 检查[满载编解码](doc/tests/Watermark.FillSpec.md)。`--fill-e2e` 在高 36、宽 96 的灰图上演示 `test_message` 的 24 位前缀 `tes` 如何解开平票。

用 `--payload` 检查[字节与文本编解码](doc/tests/Watermark.PayloadSpec.md)。用 `--payload-e2e` 单独验证擦掉一份水印后能否恢复 `frederica`。

用 `--redundancy` 运行[重复编码与多数表决测试](doc/tests/Watermark.RedundancySpec.md)。[按位置收集选票](doc/algorithms/Repetition.md)解释了如何从重复的整条消息恢复各位，以及为什么解码时要保留总份数。

<details>
<summary>展开测试模块与排错指南</summary>

| 模块 | 相关测试选项 | 检查内容 |
|---|---|---|
| [Main](doc/tests/Main.md) | `--all` | 选择测试组并检查矩阵基础操作 |
| [CommandSpec](doc/tests/CommandSpec.md) | `--cli-frontend`、`--cli`、`--cli-e2e` | 从参数、布局和计划文件到跨进程恢复 |
| [AlgebraSpec](doc/tests/AlgebraSpec.md) | `--algebra` | 核对内积的形状和索引 |
| [AlphaSpec](doc/tests/AlphaSpec.md) | `--alpha` | 检查透明度通道的独立性 |
| [BlockViewSpec](doc/tests/BlockViewSpec.md) | `--blocks` | 验证边缘块几何与重组 |
| [CacheSpec](doc/tests/CacheSpec.md) | `--cache` | 检查惰性与缓存命中 |
| [CoefficientSpec](doc/tests/CoefficientSpec.md) | `--coefficient`、`--wm-setup` | 对照完整变换检查单系数操作 |
| [ColorSpaceSpec](doc/tests/ColorSpaceSpec.md) | `--color` | 验证亮度权重与带符号色差 |
| [ImageBlockSpec](doc/tests/ImageBlockSpec.md) | `--blocks` | 验证各图像平面使用相同区域 |
| [ImageIOSpec](doc/tests/ImageIOSpec.md) | `--io` | 检查自动识别、读取失败和写出边界 |
| [ImageSpec](doc/tests/ImageSpec.md) | `--image` | 验证投影和像素级变换 |
| [JuicyPixelsSpec](doc/tests/JuicyPixelsSpec.md) | `--codec` | 验证 RGB8 和 YCbCr8 的通道顺序与坐标转换 |
| [QuantizationSpec](doc/tests/QuantizationSpec.md) | `--quantization` | 检查字节量化与半值 |
| [RGBASpec](doc/tests/RGBASpec.md) | `--rgba-codec`、`--rgba-io` | 区分 RGBA 内存布局和文件往返 |
| [RoundTripSpec](doc/tests/RoundTripSpec.md) | `--roundtrip` | 建立未改动系数时的基准 |
| [TransformSpec](doc/tests/TransformSpec.md) | `--dct`、`--dct2` | 核对归一化、能量和二维轴序 |
| [Watermark.BlockSpec](doc/tests/Watermark.BlockSpec.md) | `--wm-setup`、`--wm-block` | 确认一个完整块只承载一位 |
| [Watermark.PlanSpec](doc/tests/Watermark.PlanSpec.md) | `--plan` | 检查容量边界和自动选参 |
| [Watermark.PngSpec](doc/tests/Watermark.PngSpec.md) | `--wm-setup`、`--wm-png` | 区分字节量化和 PNG 读回 |
| [Watermark.QIMSpec](doc/tests/Watermark.QIMSpec.md) | `--wm-setup`、`--qim` | 检查正负格点、中点和扰动 |
| [Watermark.FillSpec](doc/tests/Watermark.FillSpec.md) | `--fill`、`--fill-e2e` | 验证容量、尾部选票、首个平票和 PNG 读回恢复 |
| [Watermark.PayloadSpec](doc/tests/Watermark.PayloadSpec.md) | `--payload`、`--payload-e2e` | 验证位序、UTF-8 错误和 PNG 表决恢复 |
| [Watermark.RedundancySpec](doc/tests/Watermark.RedundancySpec.md) | `--redundancy` | 验证副本顺序、误码纠正与平票位置 |
| [Watermark.Support](doc/tests/Watermark.Support.md) | `--watermark` | 共享数值断言与合成样本 |

</details>
