# JuicyPixelsSpec · 验证 RGB8 和 YCbCr8 的通道顺序与坐标转换

[项目首页](../../README.md) · [测试源码](../../test/JuicyPixelsSpec.hs) · [IO.Codec.JuicyPixels](../modules/IO.Codec.JuicyPixels.md)

交错像素往返时，各矩阵平面具有独立的偏移和步幅。单行、单列、零维与普通矩形可以暴露不同的坐标错误。

`decodeImage8` 的 YCbCr8 样例覆盖 0、128 和 255 附近的字节，并逐平面核对 2 行 3 列的结果。`fromYCbCr8` 应保留空轴和另一轴的长度。其余不支持的像素布局逐一检查错误消息中的实际格式名。

## 运行相关测试

```sh
cabal test --test-options=--codec --test-show-details=direct
```

## 如何定位失败

若只有非方形图片出错，检查库内 `(row,col)` 和 JuicyPixels 的 `(x,y)` 是否恰好交换一次。若只有裁剪失败，检查打包是否按逻辑位置取样。
