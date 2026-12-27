# ImageSpec · 验证投影和像素级变换

[项目首页](../../README.md) · [测试源码](../../test/ImageSpec.hs) · [Data.Image](../modules/Data.Image.md) · [Data.Color](../modules/Data.Color.md)

把颜色拆成通道采样器并重建 RGB，使用非数字灰度和不同色差值检查通用行为。跨样本类型的像素运算还检查中间结果的精度。

## 运行相关测试

```sh
cabal test --test-options=--image --test-show-details=direct
```

## 如何定位失败

当每个通道单独正确、合并结果却错误时，检查 `mapPixel` 的投影和算术类型。涉及字节相加时先扩展样本类型。
