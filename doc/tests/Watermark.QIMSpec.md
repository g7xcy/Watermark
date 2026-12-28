# Watermark.QIMSpec · 检查正负格点、中点和扰动

[项目首页](../../README.md) · [测试源码](../../test/Watermark/QIMSpec.hs) · [Watermark.QIM](../modules/Watermark.QIM.md)

构造组拒绝无效步长。QIM 组覆盖两种比特、正负系数、精确中点、重复嵌入和半步内扰动。可用 `--embed-bit` 和 `--extract-bit` 分开调试。

## 运行相关测试

```sh
cabal test --test-options=--wm-setup --test-show-details=direct
cabal test --test-options=--qim --test-show-details=direct
```

## 紧邻中点的回归测试

`extractBit / adjacent floating-point values around midpoints` 取步长 1，使归一化保持输入不变。每行依次检查中点左侧相邻的 `Double`、中点本身和右侧相邻的 `Double`。

| 左邻值 | 中点 | 右邻值 | 预期比特（从左到右） |
|---:|---:|---:|---|
| −0.5000000000000001 | −0.5 | −0.49999999999999994 | `One`, `Zero`, `Zero` |
| 0.49999999999999994 | 0.5 | 0.5000000000000001 | `Zero`, `One`, `One` |

两行的中点都应与右邻值判为同一比特。旧实现会把 0.49999999999999994 误判为 `One`，因此只测试精确中点无法捕获这个错误。

## 如何定位失败

先把输入除以步长，确认当前变量是全局索引还是陪集内位置。复现半格边界时选 0.25 等可精确表示的二进制分数。
