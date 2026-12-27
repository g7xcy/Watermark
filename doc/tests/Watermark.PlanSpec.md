# Watermark.PlanSpec · 检查容量边界和自动选参

[项目首页](../../README.md) · [测试源码](../../test/Watermark/PlanSpec.hs) · [Watermark.Plan](../modules/Watermark.Plan.md)

用高 19、宽 26 的固定图片比较消息长度 1、2、6、7 和 24，再验证 25 位超出容量。还检查自定义 AC、非法几何、负长度和面积溢出。

## 运行相关测试

```sh
cabal test --test-options=--plan --test-show-details=direct
```

## 如何定位失败

刚好装满就切换到更小块时，检查容量比较是否包含等号。尺寸不变而步长变化时，可用位数应保持相同。
