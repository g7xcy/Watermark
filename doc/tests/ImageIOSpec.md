# ImageIOSpec · 检查自动识别、读取失败和写出边界

[项目首页](../../README.md) · [测试源码](../../test/ImageIOSpec.hs) · [IO.IO](../modules/IO.IO.md)

PNG 往返按通道核对。另用没有格式扩展名的 BMP 检查按内容识别文件。缺失或无效内容应返回 `Left`。已有目标文件在空图写出失败后仍应保留。

`readImage8` 的测试在临时目录生成全部输入，运行时无需外部图片。

- 将 RGB8 PNG 写进扩展名为 `.jpg` 的文件，检查解码后仍得到 `RGB8`。
- 对 RGBA8 PNG 检查完整的四个平面，特别验证 alpha 为零时的 RGB 值。
- 将 11×7 彩色 JPEG 写进 `.bin` 文件，逐像素对照 `JP.readJpeg` 的 Y、Cb、Cr。JPEG 压缩本身有损，因此以解码结果为基准。两个严格入口应拒绝该 YCbCr8 输入。
- 灰度、RGB16、损坏数据与缺失文件均应得到带非空消息的 `Left`。

## 运行相关测试

```sh
cabal test --test-options=--io --test-show-details=direct
```

## 如何定位失败

先区分路径和解码错误，再看像素格式。若已有文件被截短，检查尺寸验证是否发生在打开写入目标之前。
