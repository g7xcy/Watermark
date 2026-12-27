# Watermark.BlockSpec · 确认一个完整块只承载一位

[项目首页](../../README.md) · [测试源码](../../test/Watermark/BlockSpec.hs) · [Watermark.Block](../modules/Watermark.Block.md)

配置测试拒绝 DC、越界频率与错误形状。实际写入用完整 DCT 比较目标位置和其他频率。读取用独立合成的已知 AC，避免读写双方互相掩盖错误。

## 运行相关测试

```sh
cabal test --test-options=--wm-setup --test-show-details=direct
cabal test --test-options=--wm-block --test-show-details=direct
```

## 如何定位失败

若读取已知 AC 正确但往返失败，检查修改回调及步长。若只有转置裁剪或重复覆盖失败，分别检查坐标和目标值是否被当作增量使用。
