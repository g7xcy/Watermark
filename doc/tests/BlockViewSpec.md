# BlockViewSpec · 验证边缘块几何与重组

[项目首页](../../README.md) · [测试源码](../../test/BlockViewSpec.hs) · [Data.BlockView](../modules/Data.BlockView.md)

构造非整除网格并逐块核对原点及实际尺寸，再覆盖极大尺寸、非法块大小、无效形状与空轴。`--blocks` 同时运行多通道图像块测试。

## 运行相关测试

```sh
cabal test --test-options=--blocks --test-show-details=direct
```

## 如何定位失败

右下角尺寸错误时检查余数。若只有极大尺寸失败，检查向上取整的加法溢出。重组报告 `InvalidBlockShape` 时可直接比较失败位置的期望形状和实际形状。
