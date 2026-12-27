# Main

[返回项目首页](../../README.md) · [查看源码](../../app/Main.hs)

`app/Main.hs` 是可执行组件 `watermark` 的入口。当前版本只打印一行问候。实际的图像与水印接口由库提供。

## 确认可执行程序的当前职责

在仓库根目录运行。

```sh
cabal run exe:watermark
```

构建信息之后可见 `Hello, Haskell!`。该命令不会读取或修改图片。

## 使用时要留意什么

需要操作样本时在仓库根目录启动 `cabal repl lib:watermark`，导入 `Watermark.Embedding`。测试组件也有一个名为 `Main` 的入口，位于 `test/Main.hs`，由 `cabal test` 调用。

## 延伸阅读

[从写入到 PNG 读回](../algorithms/RoundTrip.md) · [Main](../tests/Main.md)
