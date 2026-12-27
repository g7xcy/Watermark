# JuicyPixelsSpec · 验证 RGB8 的布局和坐标转换

[项目首页](../../README.md) · [测试源码](../../test/JuicyPixelsSpec.hs) · [IO.Codec.JuicyPixels](../modules/IO.Codec.JuicyPixels.md)

交错像素往返时，各矩阵平面具有独立的偏移和步幅。单行、单列、零维与普通矩形可以暴露不同的坐标错误。

## 运行相关测试

```sh
cabal test --test-options=--codec --test-show-details=direct
```

## 如何定位失败

若只有非方形图片出错，检查库内 `(row,col)` 和 JuicyPixels 的 `(x,y)` 是否恰好交换一次。若只有裁剪失败，检查打包是否按逻辑位置取样。
