# Watermark.PngSpec · 区分字节量化和 PNG 读回

[项目首页](../../README.md) · [测试源码](../../test/Watermark/PngSpec.hs) · [Watermark.Embedding](../modules/Watermark.Embedding.md) · [IO.IO](../modules/IO.IO.md)

准备组比较两个不同幅度的单系数位移。PNG 组把标记图真实写盘再重读，检查提取消息、透明度以及未使用区域的像素。手动、自动和矩形块都有覆盖。

## 运行相关测试

```sh
cabal test --test-options=--wm-setup --test-show-details=direct
cabal test --test-options=--wm-png --test-show-details=direct
```

## 如何定位失败

先看 `--wm-block` 是否通过。再比较内存 RGBA8 提取与 PNG 读回提取的位串，判断误差在写盘前还是写盘后出现。
