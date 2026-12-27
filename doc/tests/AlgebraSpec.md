# AlgebraSpec · 核对内积的形状和索引

[项目首页](../../README.md) · [测试源码](../../test/AlgebraSpec.hs) · [Algebra.Vector](../modules/Algebra.Vector.md) · [Algebra.Matrix](../modules/Algebra.Matrix.md)

有符号向量切片的首尾放入不属于切片的值，检查计算是否越过逻辑区间。矩阵测试把等面积异形、转置视图、生成式第二操作数分开处理。

## 运行相关测试

```sh
cabal test --test-options=--algebra --test-show-details=direct
```

## 如何定位失败

若长度不一致仍得到数值，先检查 zip 截短前的验证。若空输入触发生成器，查看遍历的边界。视图失败时再确认采样函数使用的坐标。
