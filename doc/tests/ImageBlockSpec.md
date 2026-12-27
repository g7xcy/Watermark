# ImageBlockSpec · 验证各图像平面使用相同区域

[项目首页](../../README.md) · [测试源码](../../test/ImageBlockSpec.hs) · [Image.Block](../modules/Image.Block.md) · [Data.BlockView](../modules/Data.BlockView.md)

对包含 alpha 的残块核对共享范围，用独立视图的 RGB 检查步幅，再比较分块转灰与整图转灰的结果。空图也应保留两个维度。

## 运行相关测试

```sh
cabal test --test-options=--blocks --test-show-details=direct
```

## 如何定位失败

将失败位置对照 `BlockViewSpec`。若单平面重组正常，检查投影后的通道顺序、局部坐标，以及重组时的平面形状。
