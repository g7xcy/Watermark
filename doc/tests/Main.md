# Main · 选择测试组并检查矩阵基础操作

[项目首页](../../README.md) · [测试源码](../../test/Main.hs) · [Data.Matrix](../modules/Data.Matrix.md)

测试入口收集每个具名 IO 动作，逐项捕获异常并打印结果。任一失败使进程返回非零状态。该模块也直接检查矩阵构造、逐项映射、行列操作、转置和裁剪。

## 运行相关测试

```sh
cabal test --test-options=--all --test-show-details=direct
```

## 如何定位失败

只跑 `--baseline` 可查看基础模块，`--next` 覆盖图像与变换扩展，`--watermark` 覆盖水印组，其中 `--redundancy` 可单独检查[重复编码与表决](Watermark.RedundancySpec.md)。无参数运行没有覆盖全部编辑、分块和冗余编码用例，最终验收请使用 `--all`。
