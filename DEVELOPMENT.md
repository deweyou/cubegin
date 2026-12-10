# Cubegin 开发指南

## 开发

需要 Rust 1.96.0、Node >=22.12 和 pnpm 10。Rust 构建由 Cargo 编排，
两个调试台和官网共用 Nuxt 开发服务。

```sh
cargo xtask check
pnpm install --frozen-lockfile
cargo install wasm-bindgen-cli --version 0.2.126 --locked
cargo xtask build-sdk web
pnpm lint
pnpm check
pnpm test
pnpm exec playwright install chromium
pnpm test:e2e
pnpm dev
```

「打乱生成」位于 <http://127.0.0.1:4489/playground/scramble/>，支持标准打乱、多盲、训练打乱和最终状态展开图。英文版位于 `/en/playground/scramble/`。访问 `/playground/` 或 `/en/playground/` 会跳转到对应语言的「打乱生成」。

「打乱生成」在浏览器本地记住上次使用的模式、项目、种子、训练案例、当前输入和已预览的打乱。多盲批次按生成时的种子和数量恢复。「复制配置链接」将当前设置写入分享链接。

「魔方渲染」位于 <http://127.0.0.1:4489/playground/render/>，英文版位于 `/en/playground/render/`。原 `/render-playground/` 和 `/en/render-playground/` 链接会跳转到新地址。项目、公式草稿、视图、相机角度、回放步数、朝向、逐项目配色、隐藏面距离和背景均保存在本地浏览器。两个调试台仍可导入已有配置链接。导入时链接配置优先，并清理地址栏中的配置参数。例如 `/playground/render/?event=333&alg=R+U&step=1` 会在完成 R 后打开。

Playwright 本地测试使用 Nuxt 开发服务，CI 使用同一提交生成的官网静态产物。

```sh
node scripts/verify-legacy.mjs # 可选：调用旧实现做独立语义校验
cargo xtask build-sdk native
node scripts/test-swift.mjs   # macOS：真实 Swift 绑定与原生动态库
cargo xtask verify-packages  # 在独立消费项目安装 npm 压缩包
cargo xtask release --version 0.1.0 --dry-run
```

### Cubegin 官网

官网位于 `apps/web`，使用 Nuxt、Vue、TypeScript、Tailwind CSS 和 shadcn-vue。
官网开发和 Cloudflare 构建使用仓库根目录版本文件指定的 Node 22.23.4。启动开发服务后，
在 <http://127.0.0.1:4489/> 预览中文首页，英文首页为 `/en`。隐私政策位于
`/privacy` 和 `/en/privacy`。

```sh
pnpm --filter @cubegin/web dev
pnpm --filter @cubegin/web check
pnpm build:site
```

`pnpm build:site` 先构建 Web SDK 的绑定和 WASM，再生成官网静态文件。
已生成同一提交的 SDK 产物时，可直接运行 `pnpm --filter @cubegin/web generate`。

静态部署目录为 `apps/web/.output/public`。如需按请求 SSR，运行
`pnpm --filter @cubegin/web build`，再启动 `node apps/web/.output/server/index.mjs`。
两种构建都从仓库根目录下的[隐私政策](docs/privacy-policy.md)生成正文。
iOS 也将同一份文件打包进 App，供离线查看。
网页使用的 shadcn-vue 组件按 [MIT 许可](apps/web/LICENSE.shadcn-vue) 引入。Playground 的标签页、选择器、滑块等来自 [shadcn-vue New York v4 registry](https://github.com/unovue/shadcn-vue/tree/d2684d8/apps/v4/registry/new-york-v4/ui)，并沿用站点的主题变量。

两个调试台通过顶部主导航的「调试台」下拉菜单切换。宽屏使用左侧预览和右侧设置，窄屏将设置排在预览下方。「魔方渲染」使用 Web SDK 的 `cubegin/render`，支持二至七阶、FTO、Square-1、Megaminx、Pyraminx、Skewb 和魔表。魔表支持透视和正视，以及指针、按钮、四角拨轮和翻面的打乱回放。Web 渲染器根据拼块姿态绘制拨轮，并为外壳、表盘和按钮补充倒角与层次。立体视图支持固定相机、拖动缩放和自动绕转。固定相机使用各魔方的默认视角，FTO 的角朝前和棱朝前各有预设。切换视图保留当前公式步数。距离滑杆按魔方配置显示，并以魔方尺寸的百分比表示。

朝向按各魔方的几何结构提供有效的顶面与前面组合。金字塔用底面作为参照，Square-1 的顶面可选 U 或 D。FTO 的默认朝向在角朝前时显示 U / F，在棱朝前时显示 R / F。五魔方的立体视图参照 D / DBL，俯视图参照 U / F。切换视图保留已选朝向。配色按当前朝向逐面编辑。取消勾选色块旁的复选框后，这组贴纸使用统一的「未选中颜色」，默认是灰色。选色面板也可以隐藏贴纸并保留魔方本体。设置跟随贴纸转动，切换魔方后再切回来会保留本次页面里的设置，PNG 和视频导出沿用这些设置。

背景可选默认、透明或自定义。默认模式的预览随主题变化，PNG 保留透明背景。自定义颜色同时用于预览、PNG 和视频。透明模式下，视频使用浅灰色背景。

魔方选择器复用 iOS 资源目录中的 `Event-*.imageset/icon.svg` 图标。

「导出」可下载当前帧的 1400 × 1400 px 透明 PNG，也可按当前构图导出已应用公式的完整视频。视频在浏览器本地生成，使用浏览器支持的 MP4 或 WebM 格式，录制过程中可以取消。

`Top` 视图中，二至七阶和 Megaminx 把相邻贴纸折到主面边缘。二至七阶顶层转动时，贴合的侧边随层转动。三阶可选择显示下层。Square-1 同时展示上下两层和中层切片，Pyraminx 从尖顶上方向下看。Skewb 的 `Diagram` 展开两个侧面。


正式官网设置 `NUXT_PUBLIC_SITE_URL` 为根域名，例如 `https://example.com`。静态站在构建前设置，SSR 在运行时设置。
该值用于生成 canonical、语言互链、分享图绝对地址和 `/sitemap.xml`。网站地图包含中英文首页、Playground 和隐私政策。
未配置正式域名时省略这些绝对地址，`robots.txt` 也省略网站地图声明。

官网的 `robots.txt` 允许搜索引擎抓取公开页面，限制已知的训练爬虫及 `/api/`。
反馈页带 `noindex`，独立反馈 Worker 也声明其接口不可索引。公开页面实际拦截由部署侧执行。
使用 Cloudflare 托管或代理时，可以在 [AI Crawl Control](https://developers.cloudflare.com/ai-crawl-control/features/manage-ai-crawlers/)
开启训练爬虫拦截，并保留正常搜索引擎访问。

Cloudflare Workers Static Assets 使用根目录的 `wrangler.jsonc`。连接 GitHub 时，Worker
名称填 `cubegin-web`，生产分支填 `main`，构建根目录保留为仓库根目录，不要改为
`apps/web`。构建环境需按仓库的版本锁定安装 Rust、WASM target 和 `wasm-bindgen-cli`。Cloudflare Workers Builds 可用以下构建命令。

```sh
set -e
curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain none
. "$HOME/.cargo/env"
cargo install wasm-bindgen-cli --version 0.2.126 --locked
pnpm build:site
```

如果环境已有对应工具链，直接运行 `pnpm build:site`。部署命令为 `pnpm exec wrangler deploy`。
使用预览环境验收首页、两种语言的 Playground、隐私政策和反馈页。

### 反馈与评价

App 原生反馈页和官网的 `/feedback`、`/en/feedback` 共用 Cloudflare Worker 的
`POST /api/feedback`。两个客户端都接受去掉首尾空白后 1 至 200 个 UTF-16 单元的正文、
选填邮箱和最多三张截图。网页会在当前浏览器记住上一次成功提交的邮箱，清空邮箱时删除它。
客户端会将截图转换为 JPEG，每张最多 1,000,000 字节。Worker 也接受 PNG，将截图作为邮件
附件发送。邮件正文末尾注明来源；iOS 另附硬件型号、系统与 App 版本、安装 ID 和已有的用户 ID。
官网页脚居中提供 GitHub 仓库和邮件联系入口，App Store Support URL 可填对应语言的首页。

本地启动 Worker 和官网，对测试收件箱的发信由 Wrangler 模拟。

```sh
npx wrangler dev --config apps/feedback/wrangler.toml
pnpm --filter @cubegin/web dev
```

验证限流时另启一个空的本地 Worker 实例。在另一个终端运行集成测试。

```sh
npx wrangler dev --config apps/feedback/wrangler.toml --port 4491 --persist-to "$(mktemp -d)"
node --test apps/feedback/worker.test.mjs
```

正式部署前，在 Cloudflare 为发件域名启用 Email Routing，并验证指定的 Gmail
收件地址。将 `apps/feedback/wrangler.toml` 复制为同目录下的
`wrangler.production.toml`，填写以下配置。生产配置含私人收件地址，已从 Git 排除。

| 配置 | 用途 |
| --- | --- |
| `FEEDBACK_FROM` | 已启用 Email Routing 的域名下的发件地址 |
| `FEEDBACK_TO` 和 `send_email.destination_address` | 同一个已验证的 Gmail 收件地址 |
| `FEEDBACK_ORIGINS` | 允许的官网来源，多个来源用逗号分隔 |
| `NUXT_PUBLIC_FEEDBACK_ENDPOINT` | 官网表单使用的 Worker HTTPS URL，包含 `/api/feedback`。与官网同源时可以省略 |
| `NUXT_PUBLIC_APP_STORE_ID` | 官网下载链接、Safari Smart App Banner 和评价入口使用的 App Store 数字 ID，默认为 Cubegin 的 `6838818301` |

部署命令为 `npx wrangler deploy --config apps/feedback/wrangler.production.toml`。
静态官网应在构建前配置公开变量。iOS 默认提交到 `https://cubegin.deweyou.me/api/feedback`，
模拟器 Debug 默认提交到本机 `http://localhost:4490`。可用 `CUBEGIN_FEEDBACK_BASE_URL`
指定其他 Worker 的 HTTPS 基础地址，用 `CUBEGIN_APP_STORE_ID` 配置评价链接。

Worker 对每个 IP 每分钟约限制 5 次请求。单个 SQLite Durable Object 在滚动一小时内
最多预留 30 次发信尝试，包含上游失败，并在 24 小时内记录提交状态以处理重试。
部署后分别验证匿名提交、Reply-To 和三张接近 1 MB 的附件，并在 Workers
观测中核对 CPU 时间。公开域名也可以在 Worker 前配置路径级限流，拦截流量尖峰。


## CI 检查

各 workflow 根据自己声明的路径触发。Rust Core 改动会触发 Rust、Web、Apple 和
Android 检查，纯 Markdown 改动走文档检查。共享隐私政策作为 App 构建输入，也触发 Apple 检查。
Apple SDK 和 iOS App 共用一次 XCFramework 构建。合入前确认受影响的检查已通过。参见 [CI 验收](docs/ci.md)。

## 构建产物与产品接入

以下构建命令均在本仓库根目录执行。SDK 构建机器需要 Rust；产品仓库消费构建好的
二进制和语言绑定。`build-sdk native` 用于生成宿主机绑定／库并做冒烟测试；
移动端产物使用下面的 iOS、Android 构建命令。

| 平台 | 构建与打包命令 | 产物 |
| --- | --- | --- |
| iOS | `cargo xtask build-sdk ios` | `dist/CubeginFFI.xcframework`、对应 `.zip`、`sdk/swift/Generated/Cubegin.swift` |
| Android | `cargo xtask build-sdk android` | `dist/android/cubegin.aar`、`dist/maven/` 本地 Maven 仓库（AAR、POM、源码包） |
| Web | `cargo xtask verify-packages` | `dist/cubegin-0.1.0.tgz`，包含 JS、类型声明和 WASM |
| Rust | `cargo xtask verify-rust-packages` | `dist/rust/` 下的 7 个已验证 crate 压缩包 |

### iOS：通过本地 Swift Package 接入

需要 Apple Silicon Mac、Xcode、Node 和仓库固定版本的 Rust：

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
cargo xtask build-sdk ios
```

构建包含 iOS arm64 真机、arm64／x86_64 模拟器及 macOS arm64，并运行 SwiftPM
消费测试；不包含 Intel macOS。最低支持 iOS 15。

仓库内的 [iOS App](apps/ios/DEVELOPMENT.md) 已引用根目录 Swift Package。
构建 SDK 后，打开 App 工程并选择 **CubeginApp**。
在外部 Xcode 工程中：

1. 选择 **Add Package Dependencies → Add Local**，选中本仓库根目录。
2. 给 App target 添加 **Cubegin** 产品。根目录的 [Package.swift](Package.swift)
   会同时引入生成的 Swift 封装和本地 XCFramework。
3. 导入 SDK，在应用自己的后台任务中调用：

```swift
import Cubegin

let scramble = try generateEvent(event: "333", seed: 42)
let snapshot = try evaluateEvent(event: "333", algorithm: scramble.algorithm)
print(scramble.algorithm)
```

修改 Rust 后，先重新构建 SDK，再构建 App。生成的绑定与二进制应来自同一次构建。
SVG 返回值是字符串，原生视图组件和渲染器由产品提供。Square-1 打乱图左右并排显示上下两层。项目 SVG 按图形边界裁切，四边各留 1 个 SVG 单位。

### Android：通过本地 Maven 仓库接入

将 `JAVA_HOME` 配置为 JDK 17 或 21，`ANDROID_HOME` 配置为 Android SDK 目录。
通过 SDK Manager 安装 SDK Platform 35、Build Tools 35.0.0 和 NDK 28.2.13676358。
以下环境路径是 macOS／Android Studio 示例：

```sh
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cargo install cargo-ndk --version 4.1.2 --locked
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
cargo xtask build-sdk android
```

AAR 包含 Kotlin 绑定及 `arm64-v8a`、`armeabi-v7a`、`x86_64` 原生库。
最低支持 Android API 23。构建脚本还会验证独立 Maven 消费工程。

未来位于 `apps/android/` 的 App 可通过 `../../dist/maven` 使用产物。
对于外部项目，假设产品仓库与 `cubegin` 为同级目录，在产品现有 `settings.gradle.kts` 的仓库配置中添加：

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("../cubegin/dist/maven") }
    }
}
```

在 App 模块的 `build.gradle.kts` 中添加：

```kotlin
dependencies {
    implementation("io.github.deweyou:cubegin:0.1.0")
}
```

然后在应用自己的后台任务中调用：

```kotlin
import io.github.deweyou.cubegin.*

val scramble = generateEvent("333", 42u)
val snapshot = evaluateEvent("333", scramble.algorithm)
println(scramble.algorithm)
```

通过 Maven 接入会自动带上 JNA 5.17.0。若只分发 AAR，消费方还需显式声明
`net.java.dev.jna:jna:5.17.0@aar`。修改 Rust 后重新构建／暂存 SDK。
可参考 [Android 消费工程](examples/android/build.gradle.kts)。

### 本地构建与正式发布

`dist/` 不进入 Git。当前使用本地 Swift Package、本地 Maven 仓库接入，
尚未发布远程 Swift 二进制或注册表包；只填写 Git URL 不会提供本地 XCFramework。
正式远程接入需要上传 XCFramework ZIP，并在 `sdk/swift/Artifact.json` 配置固定 URL
和 checksum，再为 Package 及匹配的绑定建立版本；Android 将带版本的 AAR、POM、
源码包发布到 Maven 仓库。产品随后固定依赖版本，详见[发包说明](docs/releasing.md)。

SDK 中的生成、求解等计算是同步接口，原生产品负责移出 UI 线程；Web 可使用
`cubegin/worker` 的 `createWorkerClient`。各端均提供 `playerTimeline`、`playerFrame`、
`playerSvg` 动画接口。浏览器播放器位于 `cubegin/render`。原生项目可消费同一套回放几何或 SVG 帧。

详见[SDK 示例](docs/sdk.md)、[架构](docs/architecture.md)、[验证](docs/testing.md)、
[来源](docs/provenance.md)和[交付状态](docs/status.md)。
旧实现保留在 Git 提交 `79a1e4c`。

### 统一产物版本与来源信息

所有 SDK/包构建流程共用版本、来源、打包时间和 SHA-256 清单。Web/npm、宿主原生、
iOS、Android、Rust crate 的清单位置见[产物说明](docs/artifacts.md)。
核心版本由 Cargo.toml 管理，App 版本独立。

iOS 构建还生成 `dist/CubeginSDK-0.1.0/`、对应 `.zip` 和 `.sha256`。将完整包复制到
产品的 `Vendor/CubeginSDK`，添加该目录为本地 Swift Package，链接 **Cubegin**。
包内包含配套绑定、二进制、测试和归属文件，产品构建不再依赖 core 仓库。
安装前验证校验值，升级时整体替换。清单记录的是打包时观察到的源码状态，
本地候选产物不代表公开发布。
