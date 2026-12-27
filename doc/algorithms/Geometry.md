# 分块坐标、边缘与容量

[返回项目首页](../../README.md) · [Data.Matrix](../modules/Data.Matrix.md) · [Data.BlockView](../modules/Data.BlockView.md) · [Image.Block](../modules/Image.Block.md) · [Watermark.Plan](../modules/Watermark.Plan.md)


同一张图需要两组计数。重组要覆盖每一个像素，水印只能分配给完整块。以高 19、宽 26、块高宽均为 8 为例，网格有 12 块，其中 6 块可以承载消息。下面从坐标推导这两个数。

## 从块坐标到像素坐标

用 $H,W$ 表示图像高宽，$h,w$ 表示标称块高宽，要求 $h,w>0$。`BlockPos (r,c)` 的左上角和实际尺寸分别为

$$
(i_0,j_0)=(rh,cw),\qquad
(h',w')=(\min(h,H-rh),\min(w,W-cw)).
$$

块内位置 $(i,j)$ 对应原图 $(i_0+i,j_0+j)$。在连续的行优先输出向量中，其下标为 $(i_0+i)W+j_0+j$。读一个裁剪或转置视图时要交给该视图的坐标映射，底层行距可能不同。

| 块坐标 | 像素原点 | 实际高 × 宽 | 消息索引 |
|---|---|---|---|
| (0,0) | (0,0) | 8 × 8 | 0 |
| (0,2) | (0,16) | 8 × 8 | 2 |
| (0,3) | (0,24) | 8 × 2 | 跳过 |
| (1,0) | (8,0) | 8 × 8 | 3 |
| (2,3) | (16,24) | 3 × 2 | 跳过 |

## 为什么出现两个不同的除法

把高度写成 $H=qh+r$，其中 $0\le r<h$。前 $q$ 行完整。只有 $r>0$ 时才需要额外一行来容纳剩余像素。宽度同理。

$$
G=\left(\left\lceil H/h\right\rceil,\left\lceil W/w\right\rceil\right),
\quad
C=\left\lfloor H/h\right\rfloor\left\lfloor W/w\right\rfloor.
$$

`generateBlocks` 用商和余数计算向上取整，避免 `H+h-1` 可能产生的整数溢出。若一条轴为空，网格在该轴的长度为 0。重组保留另一条轴的尺寸。

## 从消息索引到块坐标

令 $m=\lfloor W/w\rfloor$。对 $0\le t<C$，有 $m>0$。用 `divMod t m` 得到 $(r,c)$，反向用 $rm+c$。在例图里 $m=3$，因此第 4 位落在 `(1,0)`。若误用网格宽度 4，它就落到右缘残块。

写入只替换 $rm+c$ 小于消息长度的完整块。右侧残块、底部残块和未用的完整块保留原值。参见 [全图写入实现](../../src/Watermark/Embedding.hs) 和 [边缘块测试](../tests/Watermark.PngSpec.md)。
