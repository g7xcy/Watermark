# 步长、失真与自动选参

[返回项目首页](../../README.md) · [Watermark.Plan](../modules/Watermark.Plan.md) · [Watermark.Block](../modules/Watermark.Block.md) · [Watermark.Embedding](../modules/Watermark.Embedding.md)


一条消息是否装得下，取决于完整块数和每块携带的位数。写入后能否正确读回，还取决于步长、量化和后续处理。把这两件事分开，才能解释自动选参。

## 先检查容量

当前每个完整块只改一个 AC 系数，写入一位。对边长为 $n$ 的方块，按 [分块坐标推导](Geometry.md) 有

$$
C(n)=\lfloor H/n\rfloor\lfloor W/n\rfloor.
$$

`planAuto` 从大到小尝试 16、8、4，遇到第一个 $C(n)\ge L$ 的方案就返回。$L$ 是消息位数。对高 19、宽 26 的图，实际选择如下。

| 消息位数 | 块尺寸 | 频率 $(u,v)$ | 步长 | 容量 |
|---|---|---|---:|---:|
| 0 或 1 | 16 × 16 | (4,6) | 0.08 | 1 |
| 2 至 6 | 8 × 8 | (2,3) | 0.04 | 6 |
| 7 至 24 | 4 × 4 | (1,1) | 0.02 | 24 |
| 25 及以上 | 返回容量错误 | — | — | 24 |

`planWith` 对矩形块取 $(\lfloor h/4\rfloor,\lfloor 3w/8\rfloor)$，尽量选择相近的相对频率。若结果是 DC，优先试 $(0,1)$，其次试 $(1,0)$。1×1 块中没有 AC，无法使用。预设对应当前实现，尚未经过大样本最优化。

## 为什么预设步长随边长增长

根据 [单系数修改](Coefficient.md)，空间扰动是 $\delta B_{uv}$。正交归一基的 Frobenius 范数等于 1，因此块内误差平方和为 $\delta^2$。由 [QIM 最近点](QIM.md) 得 $|\delta|\le\Delta$。

$$
\operatorname{RMS}(A'-A)
=\sqrt{\frac{\delta^2}{hw}}
=\frac{|\delta|}{\sqrt{hw}}
\le\frac{\Delta}{\sqrt{hw}}.
$$

对方块取 $\Delta=n/200$，三组预设在字节量化之前的亮度 RMS 上界都是 0.005，相当于 1.275 个 8 位亮度等级。这是整块均方根上界，个别像素变化可能更大。实际误差还取决于原系数在格点之间的位置。

## 用字节舍入估计判决余量

若没有钳制和其他处理，[每个像素的亮度误差](Color.md) 至多为 $1/510$。记误差矩阵为 $E$，用柯西–施瓦茨不等式得到

$$
|\langle E,B_{uv}\rangle_F|\le\|E\|_F\|B_{uv}\|_F
\le\frac{\sqrt{hw}}{510}.
$$

8×8 块的保守上界约为 0.01569。$\Delta=0.04$ 的半步为 0.02，大于此上界。$\Delta=0.02$ 的半步为 0.01，单凭该上界无法断定会不会错。真实误差投影可能远小于界。

这个推导忽略浮点舍入，也不覆盖高光或暗部钳制、JPEG 压缩、缩放、裁剪。比较步长时应固定图像、频率、块尺寸和消息，分别记录误码率和像素变化。参见 [PNG 实验](RoundTrip.md)。
