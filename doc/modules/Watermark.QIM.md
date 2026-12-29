# Watermark.QIM

[返回项目首页](../../README.md) · [查看源码](../../src/Watermark/QIM.hs)

`mkStep` 验证有限正步长，`stepSize` 取出其数值。`embedBit` 在目标奇偶格点中找最近点。`extractBit` 在全部格点中判定最近点的奇偶性。

`fromBool` 将 `False`、`True` 分别转换为 `Zero`、`One`，`toBool` 做逆转换。[Watermark.Payload](Watermark.Payload.md) 用这对函数在布尔值和水印比特之间转换。

## 写入一个比特并验证读取结果

在 `cabal repl lib:watermark` 中逐行执行。

```haskell
import Watermark.QIM
s <- maybe (fail "bad step") pure (mkStep 0.25)
map (embedBit s One) [-0.38,0,0.38]
map (extractBit s) [-0.125,0.125,0.375]
map (\b -> extractBit s (embedBit s b (-0.38))) [Zero,One]
```

依次得到 `[-0.25,0.25,0.25]`、`[Zero,One,Zero]`、`[Zero,One]`。第二行的三个输入都处于两格中间，选择较大的格点。

写入和读取都在等距时选择较大的格点。内部的 `nearestInteger` 用 `properFraction` 拆出带符号的小数部分，直接与 −0.5 和 0.5 比较，避免加半格时提前舍入。以步长 1 为例，`extractBit` 对 0.49999999999999994 返回 `Zero`，对 0.5 返回 `One`。

## 使用时要留意什么

系数以 DCT 单位计，可以为负。步长不直接对应像素字节数。限定系数和中间商为有限值，且相邻索引在 `Double` 精度下可以区分。任何正常系数都能给出一位，判出某个比特本身无法证明水印存在。

## 延伸阅读

[从陪集推导 QIM 编解码](../algorithms/QIM.md) · [步长、失真与自动选参](../algorithms/Planning.md) · [Watermark.QIMSpec](../tests/Watermark.QIMSpec.md)
