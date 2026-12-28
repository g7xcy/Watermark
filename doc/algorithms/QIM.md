# 从陪集推导 QIM 编解码

[返回项目首页](../../README.md) · [Watermark.QIM](../modules/Watermark.QIM.md) · [Watermark.Block](../modules/Watermark.Block.md)


在一个有符号的实数系数 $x$ 上写一位 $b\in\{0,1\}$。读端不知道原值，双方只共享相同的步长 $\Delta>0$ 和格点约定。先区分三个容易混淆的坐标。

| 符号 | 含义 | 从索引还原 |
|---|---|---|
| $x$ | 以 DCT 系数为单位的实数 | 原始输入 |
| $n$ | 整张网格中的整数编号 | $n\Delta$ |
| $k$ | 指定位值对应的陪集内的整数编号 | $(2k+b)\Delta$ |

## 由陪集定义写入候选

加法群 $\Delta\mathbb Z$ 有子群 $2\Delta\mathbb Z$。偶数格点组成该子群，奇数格点组成另一个陪集，商群同构于 $\mathbb Z/2\mathbb Z$。

$$
Q_0=2\Delta\mathbb Z,\qquad
Q_1=\Delta+2\Delta\mathbb Z.
$$

比特选择陪集，原系数决定取这个陪集的哪个点。相邻候选之间的距离是 $2\Delta$，整张网格相邻点之间的距离是 $\Delta$。

## 先平移，再缩放，最后取整

目标是最小化 $|x-(2k+b)\Delta|$。先放宽整数约束，解 $x=(2\tilde k+b)\Delta$。

$$
\tilde k=\frac{x-b\Delta}{2\Delta}=\frac12\left(\frac x\Delta-b\right).
$$

减去 $b\Delta$ 把本陪集的第 0 个点挪到原点。除以 $2\Delta$ 把相邻候选间距换成一个单位。得到的 $\tilde k$ 仍是实数。对任意整数 $k$ 都有

$$
|x-(2k+b)\Delta|=2\Delta\,|\tilde k-k|.
$$

右边多出的因子是固定正数，候选点的距离顺序保持不变。因此对 $\tilde k$ 本身取最近整数，就得到了最优的 $k^*$。

例如 $x=0.38$、$\Delta=0.25$、$b=0$，连续位置是 0.76，最近整数是 1，输出为 0.50。若先把 $x/\Delta$ 向下取整再除以 2，就会得到 0.5 这个非法的陪集索引，甚至把结果送入奇数格点。

## 为什么平局时加半格再向下取整

约定等距时选数值较大的格点。对整数 $m$，左中点属于 $m$，右中点属于 $m+1$。将区间整体向右平移半格，

$$
m-\tfrac12\le t<m+\tfrac12
\iff m\le t+\tfrac12<m+1
\iff m=\lfloor t+\tfrac12\rfloor.
$$

记 $R(t)=\lfloor t+1/2\rfloor$。在 GHCi 中用 `toRational` 精确表示输入，再按公式计算，便可对照 `round` 和本项目的规则。

```haskell
let ties t = (round t :: Integer, floor (toRational t + 1/2) :: Integer)
map ties ([-1.5,-0.5,0.5,1.5,2.5] :: [Double])
```

| $t$ | `round t` | $R(t)$ |
|---:|---:|---:|
| −1.5 | −2 | −1 |
| −0.5 | 0 | 0 |
| 0.5 | 0 | 1 |
| 1.5 | 2 | 2 |
| 2.5 | 2 | 3 |

`round` 平局取偶数。在 $x=-0.75$ 写入 Zero 且 $\Delta=0.25$ 时，$\tilde k=-1.5$，两候选为 −1.00 和 −0.50。本项目选择 −0.50。这也解释了负半轴上“较大”的含义。

### 为什么实际实现不用 `floor (t + 0.5)`

取小于 0.5 且离它最近的 `Double`，在 GHCi 中比较两种计算。

```haskell
let t = 0.49999999999999994 :: Double
(t < 0.5, t + 0.5, floor (t + 0.5) :: Integer)
-- (True,1.0,1)
floor (toRational t + 1/2) :: Integer
-- 0
```

精确的和是 $1-2^{-54}$，恰好位于 1 和它的前一个可表示值之间。按 IEEE 754 默认的就近舍入、平局取偶规则，加法先把这个和舍入为 1。等到 `floor` 执行时，原输入在中点左侧的信息已经丢失。

`nearestInteger` 用 `properFraction` 将有限的 $t$ 拆为 $t=a+r$。整数部分 $a$ 向零截断，余数 $r$ 保留输入的符号，且 $|r|<1$。直接比较余数即可得到

$
R(t)=
\begin{cases}
a-1 & r < -\tfrac12, \\
a   & -\tfrac12 \le r < \tfrac12, \\
a+1 & r \ge \tfrac12.
\end{cases}
$

例如 $t=-1.5$ 时，$a=-1$、$r=-0.5$，取 $a$ 正好选中较大的整数。这个实现避免了加半格带来的舍入误差。若归一化时的除法已经把输入舍入到中点，后续取整仍会按中点处理。

## 写入与读取使用不同的坐标

写入先在陪集内取整，再回到整张网格。`nearestGridIndex` 返回的是全局索引 $n$。

$$
k^*=R\left(\frac{x/\Delta-b}{2}\right),\quad
n=2k^*+b,\quad
E_\Delta(x,b)=n\Delta.
$$

读取时没有预先给定的 $b$，只需在完整网格上求最近整数，再看奇偶。

$$
D_\Delta(y)=R(y/\Delta)\bmod 2.
$$

例如 $\Delta=0.25$，原值为 −0.38。直接读原值时最近点是 −0.50，判为 Zero。写入 One 后最近的奇数格点为 −0.25，读回 One。负整数同样可以用 `even` 判定。

## 扰动能有多大

写入的最大位移是半个同类间距，即 $\Delta$。设写入后为 $n\Delta$，实际读数为 $n\Delta+e$。只要 $-\Delta/2\le e<\Delta/2$，仍判到原格点。对未知扰动方向，简洁的充分条件是 $|e|<\Delta/2$。

以写入 0.25 为例，0.125 仍读为 One，0.375 已读为 Zero。测试精确中点宜使用 0.25 这种二进制有限小数。实际 `Double` 输入还要保证系数、商和输出可表示，相邻网格可区分。继续阅读 [步长与失真](Planning.md)。
