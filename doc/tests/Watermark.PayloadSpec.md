# Watermark.PayloadSpec · 分步验证载荷编解码

[项目首页](../../README.md) · [测试源码](../../test/Watermark/PayloadSpec.hs) · [接口约定](../modules/Watermark.Payload.md) · [整图实验](../algorithms/Payload.md)

每次只传一个测试选项。四个单函数组使用固定样本，可以分别定位位序、字节对齐和 UTF-8 编解码问题。

```sh
cabal test watermark-test --test-options=--bytes-to-bits --test-show-details=direct
cabal test watermark-test --test-options=--bits-to-bytes --test-show-details=direct
cabal test watermark-test --test-options=--encode-text --test-show-details=direct
cabal test watermark-test --test-options=--decode-text --test-show-details=direct
cabal test watermark-test --test-options=--payload-e2e --test-show-details=direct
cabal test watermark-test --test-options=--payload --test-show-details=direct
```

| 选项 | 项数 | 失败时优先检查 |
|---|---:|---|
| `--bytes-to-bits` | 3 | 空输入、全零字节、每一位的权重。`0x80` 的 `One` 应排在最前面 |
| `--bits-to-bytes` | 3 | 二进制里的 `FF` 合法。尾部余 1 至 7 位时，错误里保留整个输入长度 |
| `--encode-text` | 2 | 一至四字节的字符、组合字符、NUL 和混合文本的总位数 |
| `--decode-text` | 3 | 先查位数，再拒绝孤立续字节、截断、过长编码、代理码点和超出 Unicode 范围的编码 |
| `--payload-e2e` | 1 | 三份 `frederica` 写入临时 PNG，再读回、擦掉中间副本、提取、表决并恢复原文 |
| `--payload` | 14 | 上述 12 项，加上全部 256 种字节的往返和含 NUL 的多语种文本往返 |

## 从失败结果定位问题

- **往返通过，固定样本失败。** 编解码器可能同时颠倒了位序。测试里的 `wire` 只读取手写的 0 和 1，固定样本不调用另一侧的转换函数。
- **坏输入解码成了 �。** 区分输入中合法的 `EF BF BD`（U+FFFD）与损坏的字节序列。前者必须保留，后者应返回 `Left InvalidUtf8`。
- **整图测试失败。** 先检查写入位数和容量是否都是 216，再检查未擦除的 PNG 是否逐位一致。擦除后中间 72 位应全为 `Zero`，两侧仍是原消息。最后才检查表决和文本解码。图像只在临时文件中往返，`Plan` 留在内存中。

`--watermark` 和 `--all` 都包含完整的 `--payload` 组。原有的 `--e2e` 继续单独检查图像文件往返。最终验收运行 `cabal test watermark-test --test-options=--all --test-show-details=direct`。
