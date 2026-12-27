# 单个系数的投影与修改

[返回项目首页](../../README.md) · [Algebra.Matrix](../modules/Algebra.Matrix.md) · [Signal.Transform.Coefficient](../modules/Signal.Transform.Coefficient.md) · [Signal.Transform.DCT2D](../modules/Signal.Transform.DCT2D.md)


已知空间亮度块 $A$，要把频率 $(u,v)$ 上的值从 $c$ 改成 $g(c)$。把问题分成两次计算，第一次读出当前系数，第二次把差值加回空间样本。两次都只需要一条二维基。

## 展开矩阵乘法中的一个位置

由 [二维 DCT](DCT.md) 得 $F=C_H A C_W^{\mathsf T}$。令 $p_i=C_H[u,i]$，$q_j=C_W[v,j]$。对应位置为

$$
c=F_{uv}=\sum_{i=0}^{H-1}\sum_{j=0}^{W-1}p_i A_{ij}q_j
=\langle A,B_{uv}\rangle_F,\qquad B_{uv}=pq^{\mathsf T}.
$$

`coefficientShift shape (u,v) 1` 给出按位置计算 $p_iq_j$ 的函数。`frobeniusWith` 在当前视图上逐项累加，`coefficientAt` 就得到了 $c$。没有必要分配 $H\times W$ 的基矩阵。

## 为什么要减去旧值

令 $E_{uv}$ 仅在 $(u,v)$ 处为 1。改变目标系数后的频谱为 $F'=F+\delta E_{uv}$，其中 $\delta=g(c)-c$。逆变换的线性性给出

$$
A'=C_H^{\mathsf T}F'C_W=A+\delta C_H^{\mathsf T}E_{uv}C_W=A+\delta B_{uv}.
$$

例如旧值是 0.38，目标值是 0.25，就要加 $-0.13$。直接加 0.25 会得到 0.63。`modifyCoefficient` 接受目标函数，`addCoefficient` 接受增量。已知增量时可以跳过读取。

## 其他系数为什么不变

取另一个位置 $(s,t)$。两条二维基的内积可分解为两个一维内积，各自只有同频时为 1，因此

$$
\langle A',B_{st}\rangle_F
=F_{st}+\delta\,\mathbf 1_{u=s}\mathbf 1_{v=t}.
$$

若所选位置是 AC，DC 不变，所以均值不变。这一结论针对浮点空间样本的理想运算。截断、字节舍入和图像后处理可以重新影响其他频率。

## 手算一次 2×2 修改

选 $(u,v)=(0,1)$，基的两行均为 $(1/2,-1/2)$。原块每个样本都是 0.5，初始系数为 0。增加 0.2 后，两行都成为 $(0.6,0.4)$。均值仍为 0.5，对该基重新求内积恰好得到 0.2。

`coefficientAt` 和一次非零更新各使用 $O(HW)$ 时间，两个基向量占用 $O(H+W)$ 空间，返回的新图另计。`Maybe` 让不合法的频率在计算回调前终止。可用 [单系数测试](../tests/CoefficientSpec.md) 将结果与完整 DCT 逐项对照。
