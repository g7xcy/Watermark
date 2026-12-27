# RGBASpec · 区分 RGBA 内存布局和文件往返

[项目首页](../../README.md) · [测试源码](../../test/RGBASpec.hs) · [IO.Codec.JuicyPixels](../modules/IO.Codec.JuicyPixels.md) · [IO.IO](../modules/IO.IO.md)

第一组验证像素格式、透明度的独立视图与像素交错，第二组验证读写文件。包含 alpha 为零但颜色有值的情形。

## 运行相关测试

```sh
cabal test --test-options=--rgba-codec --test-show-details=direct
cabal test --test-options=--rgba-io --test-show-details=direct
```

## 如何定位失败

编解码失败时检查 alpha 的坐标及没有预乘颜色的约定。文件读取失败时先确认样本确实具有 8 位 RGBA 格式。
