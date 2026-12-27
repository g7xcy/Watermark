# Watermark

用 Haskell 研究插画亮度通道中的数字水印。库处理内存中的矩阵和图像，PNG 文件读写由 `IO.IO` 负责。

1. [从透明通道到分块 DCT](docs/Exercises.md) · 检查不改变系数时的 RGBA8 往返。
2. [从一个系数到一串比特](docs/QIM.md) · 手算 QIM，选择块尺寸和步长，再从重新读取的 PNG 中提取信息。

## 内积与 DCT

| 模块 | 两个已有输入 | 按坐标计算第二个输入 |
|---|---|---|
| `Algebra.Vector` | `dot` | `dotWith` |
| `Algebra.Matrix` | `frobenius` | `frobeniusWith` |

两个向量长度不同或两个矩阵形状不同时，内积返回 `Nothing`。带 `With` 的函数按第一个输入的逻辑坐标取样，适合直接计算余弦基。矩阵的存储、转置和裁剪仍由 `Data.Matrix` 负责。

## 运行测试

```sh
cabal test --test-show-details=direct
cabal test --test-options=--algebra --test-show-details=direct
cabal test --test-options=--read-coeff --test-show-details=direct
```

第一条检查已完成功能，第二条单独检查内积，第三条对照完整 DCT 检查单个系数。搜索 `TODO:` 可定位剩余练习。全部完成后用 `cabal test --test-options=--all --test-show-details=direct` 验收。

在仓库根目录执行 `cabal repl lib:watermark`，然后输入 `:script repl/QIM.ghci`。脚本只使用合成数据，不读写图片文件。
