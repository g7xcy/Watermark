# ColorSpaceSpec · 验证亮度权重与带符号色差

[项目首页](../../README.md) · [测试源码](../../test/ColorSpaceSpec.hs) · [Image.ColorSpace](../modules/Image.ColorSpace.md)

用黑、白、三原色、紫色和橙色的参考值分别检查正向与逆向变换。遍历 256 个中性灰码值时，两个色差都应接近零。

## 运行相关测试

```sh
cabal test --test-options=--color --test-show-details=direct
```

## 如何定位失败

仅做往返可能掩盖两边同时交换 Cb 和 Cr 的问题。先看独立参考值，再检查是否在反变换前钳制了色差或 RGB。
