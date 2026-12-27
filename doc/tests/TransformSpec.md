# TransformSpec · 核对归一化、能量和二维轴序

[项目首页](../../README.md) · [测试源码](../../test/TransformSpec.hs) · [Signal.Transform.DCT](../modules/Signal.Transform.DCT.md) · [Signal.Transform.DCT2D](../modules/Signal.Transform.DCT2D.md)

一维测试覆盖奇偶长度、空输入、单元素、能量与双向往返。二维测试再检查矩形块、视图和固定系数增量。

## 运行相关测试

```sh
cabal test --test-options=--dct --test-show-details=direct
cabal test --test-options=--dct2 --test-show-details=direct
```

## 如何定位失败

均值相同但 DC 量级错误常与归一化有关。频率位置交换时，比较行与列使用的向量长度。两个方向一起犯错时，独立参考值比单纯往返更有用。
