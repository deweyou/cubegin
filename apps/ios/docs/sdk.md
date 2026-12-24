# Core SDK 接入

正式工程通过相对路径 `../..` 引用仓库根目录的 Swift Package，链接 **Cubegin**。
首次运行或修改 Core 后，在仓库根目录执行：

```sh
node scripts/build-ios.mjs --app-only
```

生成的 Swift 绑定位于 `sdk/swift/Generated/`，XCFramework 位于
`dist/CubeginFFI.xcframework`。App 和 SDK 独立管理版本，SDK 版本以根目录
`Cargo.toml` 为准。完整打包和独立消费验证使用 `cargo xtask build-sdk ios`。

## 调用契约

Engine.swift 在 Task.detached 上调用同步 Rust 接口，结果再回到产品状态：

- 常规项目调用 `randomEventAlgorithm(event:)`，由引擎从系统随机源生成打乱。多盲逐颗使用三盲生成器，连拧和同屏 PK 也复用常规项目入口。
- generateTraining：训练 ID、seed 与默认 optionsJson `{}` → JSON；App 解码 algorithm。
- evaluateEvent：项目 ID 与公式 → 状态与 SVG 展开图。
- solveAssist：项目、方法 JSON、公式、搜索选项 → 辅助解法 JSON。计时页为三阶、二阶、Square-1、金字塔和斜转提供项目对应的辅助方法，每个目标保留一条结果。三阶的预设名称和面片掩码仅通过 SDK 接口使用。
- solveEvent：SDK 的完整还原接口。计时页只提供专项提示，没有单独的完整还原选项。

UI 不创建模拟公式。独立 CubeginPreview 工程缺少 SDK 时会明确报错。
SDK 的 seed 是可重现接口，不构成比赛随机性认证；后台任务取消也不保证终止引擎。

保留完整 LICENSE、NOTICE、docs/provenance.md。公开分发前还需处理来源可用性与
完整依赖归属；分发说明见根目录的 [Provenance](../../../docs/provenance.md)。
