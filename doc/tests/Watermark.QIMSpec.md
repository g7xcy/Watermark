# Watermark.QIMSpec · 检查正负格点、中点和扰动

[项目首页](../../README.md) · [测试源码](../../test/Watermark/QIMSpec.hs) · [Watermark.QIM](../modules/Watermark.QIM.md)

构造组拒绝无效步长。QIM 组覆盖两种比特、正负系数、精确中点、重复嵌入和半步内扰动。可用 `--embed-bit` 和 `--extract-bit` 分开调试。

## 运行相关测试

```sh
cabal test --test-options=--wm-setup --test-show-details=direct
cabal test --test-options=--qim --test-show-details=direct
```

## 如何定位失败

先把输入除以步长，确认当前变量是全局索引还是陪集内位置。复现半格边界时选 0.25 等可精确表示的二进制分数。
