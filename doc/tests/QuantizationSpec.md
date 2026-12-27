# QuantizationSpec · 检查字节量化与半值

[项目首页](../../README.md) · [测试源码](../../test/QuantizationSpec.hs) · [Image.Quantization](../modules/Image.Quantization.md)

枚举全部 256 个字节，检查归一化间距和精确往返。另测饱和、端点以及恰好处在两个字节码值中点的输入。

## 运行相关测试

```sh
cabal test --test-options=--quantization --test-show-details=direct
```

## 如何定位失败

若单独在半整数处失败，核对是否误用了 QIM 的平局向上规则。检查乘以 255 和饱和操作的顺序。
