# CacheSpec · 检查惰性与缓存命中

[项目首页](../../README.md) · [测试源码](../../test/CacheSpec.hs) · [Data.Cache.Memoizer](../modules/Data.Cache.Memoizer.md) · [Data.Cache.Vector](../modules/Data.Cache.Vector.md)

对未访问的槽放置不能求值的表达式，检查读取其他位置是否触碰它。重复读取同一索引还要共享已需求的结果。范围外输入必须保留原函数的含义。

## 运行相关测试

```sh
cabal test --test-options=--cache --test-show-details=direct
```

## 如何定位失败

若同一值被重复计算，检查是不是每次调用都重新创建缓存。若越界列命中了下一行，检查线性化前的独立坐标验证。
