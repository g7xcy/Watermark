# DCT 基、归一化与可分离性

[返回项目首页](../../README.md) · [Algebra.Vector](../modules/Algebra.Vector.md) · [Signal.Transform.DCT](../modules/Signal.Transform.DCT.md) · [Signal.Transform.DCT2D](../modules/Signal.Transform.DCT2D.md)


DCT 让每个系数都表示信号沿某条余弦基的投影。先看长度为 $N>0$ 的一维实信号。位置 $i$ 和频率 $k$ 都从 0 开始，最大为 $N-1$。

## 为什么直流行要用不同的系数

令 $\theta_i=\pi(i+1/2)/N$，先不归一化，取 $b_k(i)=\cos(k\theta_i)$。要证明这些向量正交，只需计算余弦和 $S_m=\sum_i\cos(m\theta_i)$。

$m=0$ 时 $S_0=N$。对 $1\le |m|<2N$，使用恒等式 $2\sin(a/2)\cos((i+1/2)a)=\sin((i+1)a)-\sin(ia)$，令 $a=m\pi/N$。求和后中间项相消，有

$$
S_m=\frac{\sin(Na)}{2\sin(a/2)}=0.
$$

再用积化和差，

$$
\langle b_k,b_\ell\rangle=\tfrac12(S_{k-\ell}+S_{k+\ell}).
$$

不同频率得到 0。$k=\ell=0$ 时两项均为 $N$，向量长度为 $\sqrt N$。$k=\ell>0$ 时只有第一项是 $N$，长度为 $\sqrt{N/2}$。分别除以长度，得到正交归一矩阵

$$
C_N[k,i]=\alpha_k\cos(k\theta_i),\qquad
\alpha_0=1/\sqrt N,\quad \alpha_{k>0}=\sqrt{2/N}.
$$

## 正变换、逆变换与能量

$C_N C_N^{\mathsf T}=I$ 且矩阵是方阵，所以逆矩阵为转置。列向量信号的正变换是 $X=C_Nx$，逆变换是 $x=C_N^{\mathsf T}X$。于是 $\|X\|_2^2=x^{\mathsf T}C_N^{\mathsf T}C_Nx=\|x\|_2^2$。

取 $N=2$，两行分别为 $(1,1)/\sqrt2$ 和 $(1,-1)/\sqrt2$。输入 $(3,1)$ 时，输出 $(2\sqrt2,\sqrt2)$。两边能量都是 10。直流项记录整体水平，另一项记录差异。

## 为什么二维可以先做行再做列

令 $A$ 是 $H\times W$ 的亮度矩阵。行向量右乘 $C_W^{\mathsf T}$ 完成水平投影，再用 $C_H$ 左乘得到垂直投影。

$$
F=C_H A C_W^{\mathsf T},\qquad A=C_H^{\mathsf T}F C_W.
$$

两侧相乘可改变结合顺序，因此按行再按列和按列再按行在精确算术下等价。矩形块的两个基长度分别由高和宽决定。$F_{00}=\sqrt{HW}\,\overline A$。8×8 块全为 0.5 时，DC 为 4，所有 AC 理论上为零。

当前直接内积实现对所有行用 $O(HW^2)$，对所有列用 $O(WH^2)$。若只需要一个频率，可继续展开 [单系数公式](Coefficient.md)。空轴由矩阵操作单独处理，正交公式只用于正长度。
