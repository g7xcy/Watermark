# CoefficientSpec · 对照完整变换检查单系数操作

[项目首页](../../README.md) · [测试源码](../../test/CoefficientSpec.hs) · [Signal.Transform.Coefficient](../modules/Signal.Transform.Coefficient.md) · [Signal.Transform.DCT2D](../modules/Signal.Transform.DCT2D.md)

常量块固定 DC 的尺度，矩形脉冲固定符号和轴序。逐频率对照 `dct2`，修改后再检查其他系数与完整逆变换。`--coefficient` 包括读取和编辑，`--wm-setup` 包含频率边界。

## 运行相关测试

```sh
cabal test --test-options=--coefficient --test-show-details=direct
cabal test --test-options=--wm-setup --test-show-details=direct
```

## 如何定位失败

可用 `--read-coeff` 与 `--edit-coeff` 分开排查。若读取正确但写入多出一份原值，请核对回调给出的目标值是否已减去旧值。
