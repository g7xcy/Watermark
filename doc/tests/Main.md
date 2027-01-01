# Main · 选择测试组并检查矩阵基础操作

[项目首页](../../README.md) · [测试源码](../../test/Main.hs) · [Data.Matrix](../modules/Data.Matrix.md)

测试入口收集每个具名 IO 动作，逐项捕获异常并打印结果。任一失败使进程返回非零状态。该模块也直接检查矩阵构造、逐项映射、行列操作、转置和裁剪。

## 运行相关测试

```sh
cabal test watermark-test --test-options=--all --test-show-details=direct
```

[解析与分词](../../packages/token-parser/README.md)有独立的测试入口。以前的 `--parser` 和 `--parser-*` 改用 `cabal test token-parser-test --test-options=--parser` 等命令。独立检查 `Token` 边界可用 `cabal test token-parser-test --test-options=--tokens`。运行两个包的全部测试用 `cabal test all --keep-going --test-options=--all`。

## 如何定位失败

只跑 `--baseline` 可查看基础模块，`--next` 覆盖图像与变换扩展，`--watermark` 覆盖水印组，其中 `--redundancy` 可单独检查[重复编码与表决](Watermark.RedundancySpec.md)。

用 `--payload` 检查[字节与文本载荷](Watermark.PayloadSpec.md)，用 `--payload-e2e` 单独验证 PNG 读回后擦掉一个副本的情况。

用 `--fill` 检查[满载布局与表决](Watermark.FillSpec.md)。`--fill-e2e` 单独验证一段不完整的副本如何帮助恢复文字。无参数运行没有覆盖所有测试组，最终验收请使用 `--all`。

用 `--cli-frontend` 检查[命令文法和语义](../modules/Command.md)，可按 `--cli-options`、`--cli-syntax`、`--cli-semantics`、`--cli-args`、`--cli-line` 分步练习。`--cli` 运行全部[命令行测试](CommandSpec.md)，`--cli-e2e` 只检查独立进程。命令行测试包含在 `--all` 中，`--watermark` 保留原有库测试范围。
