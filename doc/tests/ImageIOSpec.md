# ImageIOSpec · 检查文件读取失败和写出边界

[项目首页](../../README.md) · [测试源码](../../test/ImageIOSpec.hs) · [IO.IO](../modules/IO.IO.md)

PNG 往返按通道核对。另用没有格式扩展名的 BMP 检查按内容识别文件。缺失或无效内容应返回 `Left`。已有目标文件在空图写出失败后仍应保留。

## 运行相关测试

```sh
cabal test --test-options=--io --test-show-details=direct
```

## 如何定位失败

先区分路径和解码错误，再看像素格式。若已有文件被截短，检查尺寸验证是否发生在打开写入目标之前。
