# RoundTripSpec · 建立未改动系数时的基准

[项目首页](../../README.md) · [测试源码](../../test/RoundTripSpec.hs) · [Image.ColorSpace](../modules/Image.ColorSpace.md) · [Image.Quantization](../modules/Image.Quantization.md) · [Signal.Transform.DCT2D](../modules/Signal.Transform.DCT2D.md)

对 16×24 和 9×13 图像进行亮度分块、正逆 DCT、重组和颜色还原，逐字节比较 RGBA。9×13 的 8×8 分块同时包含 8×5、1×8、1×5 三种残块。

## 运行相关测试

```sh
cabal test --test-options=--roundtrip --test-show-details=direct
```

## 如何定位失败

这里没有嵌入比特，也没有 PNG 文件操作。先确认这一组通过，再根据 `--wm-png` 判断实际写入后的恢复情况。
