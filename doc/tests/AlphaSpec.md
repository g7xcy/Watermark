# AlphaSpec · 检查透明度通道的独立性

[项目首页](../../README.md) · [测试源码](../../test/AlphaSpec.hs) · [Data.Color](../modules/Data.Color.md) · [Data.Image](../modules/Data.Image.md)

将四个不同的非数值字段拆解再重建，可暴露错误的通道投影。另用灰度加透明度、带负色差的 YCbCr 和由像素函数生成的新 alpha 覆盖通用布局。

## 运行相关测试

```sh
cabal test --test-options=--alpha --test-show-details=direct
```

## 如何定位失败

若颜色值正确但透明度异常，先核对 `WithAlpha` 对外层 `alpha` 的选择，再检查 `mapPixel` 的输出布局。
