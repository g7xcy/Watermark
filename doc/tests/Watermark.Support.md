# Watermark.Support · 共享数值断言与合成样本

[项目首页](../../README.md) · [测试源码](../../test/Watermark/Support.hs) · [Watermark.Block](../modules/Watermark.Block.md) · [Watermark.QIM](../modules/Watermark.QIM.md)

该辅助模块通过水印测试组间接运行。`expect` 比较离散结果，`near` 允许以期望值缩放的浮点误差。`require` 把意外的 `Nothing` 转化为带信息的失败。`step` 和 `config` 创建配置。

## 运行相关测试

```sh
cabal test --test-options=--watermark --test-show-details=direct
```

## 如何定位失败

`plane` 产生非对称矩阵以暴露轴序问题。`samePlane` 先检查形状，再逐坐标使用 `near`。遇到不一致时，先找出首个失败坐标和期望值，再决定是否需要讨论精度。
