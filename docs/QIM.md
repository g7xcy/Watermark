# 从一个系数到一串比特

一张高 19、宽 26 的图，分成 8×8 的块，能写几位？如果把步长加倍，答案会变吗？

先在 GHCi 中看结果，再按练习路线实现剩余函数。最后要从保存并重读的 RGBA8 PNG 中取回一串比特。提取端持有参数记录 `Plan`，无须访问原图或原消息。

## 先跑一次实验

在仓库根目录运行下面两条命令。

```sh
cabal test --test-show-details=direct
cabal repl lib:watermark
```

在 GHCi 中加载实验。脚本只使用内存中的合成数据，也可以在完成练习前运行。

```haskell
:script repl/QIM.ghci
probe 0.005
probe 0.04
preview 6
preview 7
preview 25
```

`probe` 给一块 RGB 均为 128 的灰色图像的亮度系数 `(2,3)` 加上固定增量。下表中的 $\delta$ 是这次实际移动的距离，带有符号。稍后使用的 $\Delta$ 是相邻量化格点之间的距离，始终为正。

| 增量 $\delta$ | 量化前系数 | 量化到 8 位后重测 | 改变的像素 |
|---:|---:|---:|---:|
| 0.005 | 0.005 | 约 0 | 0 / 64 |
| 0.010 | 0.010 | 0.007107 | 8 / 64 |
| 0.020 | 0.020 | 0.017158 | 24 / 64 |
| 0.040 | 0.040 | 0.037396 | 48 / 64 |
| −0.040 | −0.040 | −0.037396 | 48 / 64 |

为什么第一行完全消失？在 8×8 的正交归一化 DCT 中，两个非零频率的一维基向量的分量绝对值都不超过 $\sqrt{2/8}=1/2$。二维乘积不超过 $1/4$，所以每个像素最多变动 $0.005/4=0.00125$。原值恰在字节格点上，半个字节间距是 $1/510\approx0.001961$。所有像素都舍回了原值。PNG 无损地保留了这些已经舍入的字节。

## 选参之前，分清三个量

每个完整块只修改一个交流系数，每个系数只表达一位。设图像尺寸为 $H\times W$，块尺寸为 $h\times w$。

| 想知道什么 | 此方案下的答案 |
|---|---|
| 最多写多少位 | $\lfloor H/h\rfloor\lfloor W/w\rfloor$ |
| 系数受到多大扰动仍能保证读对 | 绝对值严格小于 $\Delta/2$ |
| 这次写入对一个块的亮度影响有多大 | 量化前的均方根改变量为 $\lvert\delta\rvert/\sqrt{hw}$，至多为 $\Delta/\sqrt{hw}$ |

**容量由完整块数决定。** 固定块尺寸时，把步长翻倍，判决余量与失真上界同时翻倍，容量不变。若保持均方根失真上界不变，可以把方块边长与步长一起翻倍。这时每块面积变为四倍，能用的块数约为原来的四分之一。步长和容量通过失真约束产生了间接联系。

为什么均方根改变量会除以 $\sqrt{hw}$？只改变一个正交归一化系数时，频域改变量的平方和是 $\delta^2$。逆变换保持平方和。空间域有 $hw$ 个样本，除以样本数再开平方就得到上式。它描述整个块的平均能量，不能保证每个像素的变化都一样小。

## 手动和自动共用同一个写入过程

```haskell
embedWith :: BlockSize -> Step -> [Bit] -> Picture
          -> Either EmbeddingError (Picture, Plan)

embed     :: [Bit] -> Picture
          -> Either EmbeddingError (Picture, Plan)

extract   :: Plan -> Picture -> Either EmbeddingError [Bit]
```

`Picture` 是 `ImageOfMatrix RGBA Word8` 的别名。两种写法接收的消息都是有限的比特列表。手动模式适合控制变量，自动模式只需提供消息和图像。两边都先计算一份 `Plan`，然后共用同一段图像处理代码。

计划层只需要消息长度和图像尺寸。在刚才的 GHCi 会话中执行下列代码，无须先做完练习。

```haskell
s <- maybe (fail "invalid step") pure (mkStep 0.04)
let hw = M.Shape (19,26)
let manual = planWith (BlockSize 8 8) s 6 hw
capacity <$> manual
blockFrequency . planConfig <$> manual
let inspect p = (carrierSize (planConfig p), stepSize (blockStep (planConfig p)), capacity p)
mapM_ (print . fmap inspect . preview) [1,6,7,25]
```

`planWith` 选择 $(\lfloor h/4\rfloor,\lfloor 3w/8\rfloor)$。若结果是直流分量，优先尝试 `(0,1)`，其次尝试 `(1,0)`。1×1 块无法承载交流系数。要单独研究其他频率，可以用 `mkBlockConfig` 建立配置，再用 `planFor` 检查容量，或直接做单块实验。

`planAuto` 依次尝试下表中的三组参数，选取第一组能容纳整条消息的参数。每个方块的边长为 $n$，实验取 $\Delta=n/200$，把各档的亮度均方根改变量上界统一到 $0.005$，约为 1.275 个 8 位灰阶。

| 块尺寸 | 频率 $(u,v)$ | 步长 | 19×26 图的容量 | 选用这档的消息长度 |
|---|---|---:|---:|---:|
| 16×16 | (4,6) | 0.08 | 1 bit | 1 bit |
| 8×8 | (2,3) | 0.04 | 6 bit | 2～6 bit |
| 4×4 | (1,1) | 0.02 | 24 bit | 7～24 bit |

25 位得到 `Left (InsufficientCapacity 25 24)`，不会截断原消息。空消息原样返回输入图像。这里的频率与步长是可复现的实验起点，选参只看几何尺寸和比特数。实际插画上的纹理、饱和色、压缩与缩放还需要专门实验。

### 读取端怎么知道参数？

同一张 19×26 的图可能用了三种网格。只看图像尺寸，读取端无法知道写入时的消息长度。`Plan` 记录图像尺寸、块配置、消息长度与容量，不含消息内容。实验阶段请保留它。读取时也可以用相同规则、相同尺寸和已知长度重建它。

`extract` 检查尺寸并依次读取指定数量的完整块。即使原图从未加过水印，任意有限系数也能被归到某个比特。**能读出一串比特，并不能证明图中有水印。** 如果将来需要单靠图片识别，下一步可在双方事先约定的位置用固定规则写入短头部，记录版本、参数编号、长度和校验信息。届时要扣除头部和冗余占用的容量。

## 练习路线

源码中搜索 `TODO:` 可以找到剩余的练习。每完成一个函数，在仓库根目录单独运行相应测试。`--qim` 与 `--coefficient` 两组互不依赖。

```sh
cabal test --test-options=--embed-bit --test-show-details=direct
```

将命令中的 `--embed-bit` 换成下表中的任一参数。默认 `cabal test` 运行 `--previous`、`--algebra`、`--wm-setup`、`--qim` 和 `--read-coeff`，不会触发练习占位函数。交卷时显式传入 `--all`。

| 参数 | 项数 | 检查内容 |
|---|---:|---|
| `--previous` | 168 | 上一轮全部功能。旧的 `--baseline` 与 `--next` 仍各自保留 |
| `--algebra` | 10 | 向量与矩阵内积、隐式输入、矩阵视图和空轴 |
| `--wm-setup` | 15 | 边界检查、参数、容量、8 位量化与文件往返 |
| `--plan` | 5 | 单独检查选参和容量，包含在上一行 |
| `--embed-bit` / `--extract-bit` | 3 / 3 | 两个方向独立使用手算样例 |
| `--qim` | 8 | 上述六项，以及扰动、幂等性、位移上界 |
| `--read-coeff` / `--edit-coeff` | 5 / 4 | 单个系数的读取与修改 |
| `--coefficient` | 9 | 两组系数测试合并 |
| `--wm-block` | 5 | 空间域的单块写入、读取和覆盖 |
| `--wm-png` | 5 | 自动与手动写入、真实 PNG 重读、边缘和透明度 |
| `--watermark` | 42 | 水印相关测试，含 15 项准备工作检查 |
| `--all` | 220 | 两轮练习与代数模块的全部测试 |

### 第 1 关 · 一个带符号的实数怎样携带信息？

编辑 `src/Watermark/QIM.hs`。先做纸笔练习，取 $\Delta=0.25$。全部格点组成加法群 $\Delta\mathbb Z$。偶数点组成子群 $2\Delta\mathbb Z$，奇数点组成它的另一个陪集。

$$
Q_0=2\Delta\mathbb Z,\qquad
Q_1=\Delta+2\Delta\mathbb Z,\qquad
\Delta\mathbb Z/2\Delta\mathbb Z\cong\mathbb Z/2\mathbb Z.
$$

比特决定选择哪个陪集，原系数决定在该陪集中取哪个代表元。

| 原系数 $x$ | 嵌入 Zero 后 | 嵌入 One 后 | 直接从 $x$ 提取 |
|---:|---:|---:|---|
| 0.38 | 0.50 | 0.25 | Zero |
| −0.38 | −0.50 | −0.25 | Zero |
| −0.25 | 0 | −0.25 | One |
| 0 | 0 | 0.25 | Zero |

以 $x=-0.38$ 为例。写 One 时最近的两个候选是 $-0.75$ 与 $-0.25$，距离分别为 0.37 和 0.13，所以选 $-0.25$。直接读取原值时，还要比较 $-0.50$。它只相距 0.12，因此原值的判决是 Zero。

#### 从实数解 $\tilde{k}$ 到整数索引 $k^*$

给定要写入的比特 $b\in\{0,1\}$，把目标陪集中的点依次编号为 $q_k=(2k+b)\Delta$，其中 $k\in\mathbb Z$。编码要找到离原系数 $x$ 最近的那个点。先允许索引取实数，解方程 $x=(2\tilde{k}+b)\Delta$，得到

$$
\tilde{k}=\frac{x-b\Delta}{2\Delta}
         =\frac{1}{2}\left(\frac{x}{\Delta}-b\right).
$$

这个数表示 $x$ 在目标陪集中的连续位置。减去 $b\Delta$ 把该陪集的第 0 个点移到原点，再除以相邻候选点的间距 $2\Delta$，每走一格就对应索引增加 1。

为什么可以直接找离 $\tilde{k}$ 最近的整数？对任意整数 $k$，有

$$
|x-q_k|
=\left|(2\tilde{k}+b)\Delta-(2k+b)\Delta\right|
=2\Delta\,|\tilde{k}-k|.
$$

所有距离都乘上了同一个正数 $2\Delta$，远近次序和平局都保持不变。因此，只需把 $\tilde{k}$ 舍入到最近的整数 $k^*$。式中的 $\tilde{k}-k$ 是相对于某个候选索引的有符号偏差。因此，应当对连续位置 $\tilde{k}$ 取整，才能直接得到格点索引。

**用第一行例子检查取整的位置。** 取 $x=0.38$、$\Delta=0.25$、$b=0$。实数解为 $\tilde{k}=0.76$，最近整数为 1，代回得到 $q_1=0.50$。若先对 $x/\Delta$ 向下取整，就会得到 $(\lfloor1.52\rfloor-0)/2=0.5$。这个索引不属于 $\mathbb Z$，代回得到的 $0.25$ 恰好落在另一个陪集里。

#### 为什么平局时要加半格再向下取整？

本题约定等距时选较大的点。因为 $\Delta>0$，较大的索引也对应较大的点。对整数 $k$，左侧中点 $k-\tfrac{1}{2}$ 归给 $k$，右侧中点 $k+\tfrac{1}{2}$ 归给 $k+1$。因此

$$
\begin{aligned}
k^*=k
&\iff k-\tfrac{1}{2}\le\tilde{k}<k+\tfrac{1}{2}\\
&\iff k\le\tilde{k}+\tfrac{1}{2}<k+1\\
&\iff k=\left\lfloor\tilde{k}+\tfrac{1}{2}\right\rfloor.
\end{aligned}
$$

把整数索引代回就得到编码后的系数。

$$
\boxed{
k^*=\left\lfloor\frac{1}{2}\left(\frac{x}{\Delta}-b\right)+\frac{1}{2}\right\rfloor,
\qquad E_\Delta(x,b)=(2k^*+b)\Delta
}
$$

Haskell 的 `round` 遇到半整数时取偶数。在 GHCi 中用 `t` 表示 $\tilde{k}$，可以直接对照两种规则。

```haskell
let compareTie t = (t, round t :: Integer, floor (t + 0.5) :: Integer)
map compareTie [-1.5, -0.5, 0.5, 1.5, 2.5]
```

| `t` | `round t` | `floor (t + 0.5)` |
|---:|---:|---:|
| −1.5 | −2 | −1 |
| −0.5 | 0 | 0 |
| 0.5 | 0 | 1 |
| 1.5 | 2 | 2 |
| 2.5 | 2 | 3 |

例如，把 Zero 写入 $x=-0.75$，仍取 $\Delta=0.25$。此时 $\tilde{k}=-1.5$，候选点为 $-1.00$ 和 $-0.50$。取较大的索引 $-1$ 得到 $-0.50$，而 `round (-1.5)` 会选索引 $-2$，得到 $-1.00$。两者都编码了 Zero，只有前者符合本题的平局约定。

#### 写入和读取的区别

```haskell
embedBit   :: Step -> Bit -> Double -> Double
extractBit :: Step -> Double -> Bit
```

- 写入只在目标陪集中找最近点，相邻候选相距 $2\Delta$，最大位移为 $\Delta$。
- 读取在全部格点中找最近点，相邻候选相距 $\Delta$。每个格点左右各有半步余量。
- 两个方向遇到精确平局都选数值较大的点。例如 $-0.125$ 在 $-0.25$ 与 0 正中间，结果是 0。读取时直接对 $x/\Delta$ 选最近的整数，再看该整数的奇偶性。
- `mkStep` 已检查步长。系数可能为负，也可能超过 1。请保留符号。实验使用有限输入，要求缩放后的相邻格点能用 `Double` 区分。整数索引可以显式标成 `Integer`。

用 $0.25$ 这样的二进制有限小数测试精确边界。对一般小数，离边界极近的计算会受到浮点舍入影响。性质测试选在 $\pm0.499\Delta$ 以内。

**自检题**　把 One 写入 0 得到 0.25。对它分别加上 $-0.125$ 与 $+0.125$，为什么一个仍是 One 而另一个变成 Zero？这个例子也解释了抗扰动保证为什么用严格小于号。

### 第 2 关 · 如何只读写一个频率？

编辑 `src/Signal/Transform/Coefficient.hs`。输入是空间域矩阵 $A$，高 $h$、宽 $w$。`Frequency (u,v)` 先竖直后水平。矩阵采样使用 `PixelPos (i,j)`。

```haskell
coefficientAt     :: Frequency -> Matrix Double -> Maybe Double
modifyCoefficient :: Frequency -> (Double -> Double)
                  -> Matrix Double -> Maybe (Matrix Double)
```

取 `dctBasis h u` 与 `dctBasis w v` 返回的两个单位向量 $p,q$，对应二维基底是外积 $B=pq^\mathsf T$。读取一个系数，就是取 $A$ 在这个基底上的投影。

$$
c=p^\mathsf T A q
 =\sum_{i=0}^{h-1}p_i\left(\sum_{j=0}^{w-1}A_{ij}q_j\right).
$$

这也等于 $A$ 与 $B$ 的 Frobenius 内积。`coefficientShift (shape m) uv 1` 给出一个按坐标求 $B_{ij}=p_i q_j$ 的函数。`Algebra.Matrix.frobeniusWith` 遍历视图中可见的 $hw$ 个样本，累加对应乘积，只需保存两条基向量。可用 `--read-coeff` 将结果与完整的 `dct2` 对照。

修改时特别注意，回调 `f` 给出的是**目标系数** $f(c)$，而已有的 `addCoefficient` 需要的是**增量** $\delta=f(c)-c$。由线性性可得

$$
A'=A+\delta B.
$$

例如让 $-0.38$ 变成 $-0.25$，应当增加 $0.13$。如果直接加 $-0.25$，结果会是 $-0.63$。越界或空轴返回 `Nothing`，不要调用回调。计算必须尊重裁剪和转置视图。

### 第 3 关 · 让两个模块组合起来

编辑 `src/Watermark/Block.hs`。尺寸检查已经写好，只需完成两个 `otherwise` 分支。`_bit` 可以改名为 `bit`。按需导入前两关的函数。

```haskell
embedBlock   :: BlockConfig -> Bit -> Matrix Double -> Maybe (Matrix Double)
extractBlock :: BlockConfig -> Matrix Double -> Maybe Bit
```

试着在 GHCi 中查看 `:t embedBit s One` 和 `:t extractBit s`。前者能放进哪个高阶函数的参数位置？后者应当如何作用在 `Maybe Double` 中？完整块也可能是矩形。使用 `blockStep` 和 `blockFrequency` 读取配置，不要写死 8 或 `(2,3)`。

只修改非直流项，浮点亮度块的均值不变。逆变换的结果可以暂时超出 $[0,1]$。恢复 RGB 后才逐通道量化，alpha 始终保留原字节。边缘块、未使用的完整块不写入信息。

## 最后一步 · 写入和读取不同的图像对象

运行 `cabal test --test-options=--wm-png --test-show-details=direct`。测试在临时路径写文件，随后重读并清理。两条互补消息使用相同的输入图像，读取函数只有 `Plan` 与重读后的图像两个参数。若希望在 GHCi 中逐步查看，完成练习后重新加载 `repl/QIM.ghci`，再执行以下例子。

```haskell
import qualified Data.Image as I
import Data.Color (RGB(..), WithAlpha(..))
let g = const 128
let img = I.generateImage 19 26 (WithAlpha (RGB g g g) (const 255)) :: Picture
let msg = [Zero,One,One,Zero,Zero,One]
(out,p) <- either (fail . show) pure (embed msg img)
extract p out
spacing <- maybe (fail "invalid step") pure (mkStep 0.04)
let manualWrite = embedWith (BlockSize 8 8) spacing msg img
fmap (capacity . snd) manualWrite
```

期望读到 `Right [Zero,One,One,Zero,Zero,One]`，手动容量为 `Right 6`。

### 为什么从 0.04 开始？

在恢复的 RGB 都没有越界、只有一次最近字节舍入时，每个颜色通道的归一化误差至多 $1/510$。亮度是三通道的非负加权平均，权重和为 1，所以每个亮度样本也满足同一上界。设亮度舍入误差矩阵为 $E$。二维基底的 Frobenius 范数为 1，由柯西–施瓦茨不等式，

$$
|\langle E,B\rangle_F|
\le \|E\|_F\|B\|_F
\le \frac{\sqrt{hw}}{510}.
$$

对 8×8 块，上界约为 0.01569。取 $\Delta=0.04$，半步为 0.02，留有余量。这个保守估计只覆盖上述理想条件，忽略浮点舍入。颜色越界被截断、重新缩放、JPEG 编码或裁剪改变块对齐后，都要另做测量。

如果浮点测试通过而 PNG 测试失败，按顺序记录原系数、目标系数、字节化后重测的系数，再检查是否有通道触及饱和端点。如果只在第二行块开始错位，检查是否把右侧不足一块的列也算进了比特序号。
