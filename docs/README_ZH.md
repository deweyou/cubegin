<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/deweyou/cubegin/main/apps/ios/Design/LegacyIcons/brand/svg/cubegin-lockup-dark.svg">
    <img src="https://raw.githubusercontent.com/deweyou/cubegin/main/apps/ios/Design/LegacyIcons/brand/svg/cubegin-lockup.svg" alt="Cubegin logo" width="260">
  </picture>
</p>

[![English](https://img.shields.io/badge/English-blue)](https://github.com/deweyou/cubegin/blob/main/docs/README.md) [![中文](https://img.shields.io/badge/%E4%B8%AD%E6%96%87-blue)](https://github.com/deweyou/cubegin/blob/main/docs/README_ZH.md)

Cubegin 是一个魔方速拧计时和训练项目，包含原生 iPhone、iPad App 和可复用的 Rust 魔方引擎。

## iPhone 和 iPad App

用计时器或手动录入记录还原用时，按项目和训练类型练习打乱，分组管理成绩，查看滚动平均和统计图表，并通过 iCloud 在设备间同步成绩和分组。导入 DCTimer 历史成绩前可逐组调整项目。点计时页的 ✨ 可选择当前项目支持的还原方法。可选六套界面配色，文字、单色图标和计时数字随主题变化。App 使用 SwiftUI，支持 iOS 和 iPadOS 26 及以上版本，界面提供简体中文、繁体中文、英语、日语和韩语。

在「工具 → 多人 PK」中，2–4 人可以共用一台设备和同一条打乱，分别计时。按平均成绩或胜场排名，赛后可以分享战报。在「PK 历史」中左滑一场对局即可删除。开启 iCloud 同步后，已有对局、新对局和删除操作会同步到同一账号的其他设备。临时昵称不会保存。

三阶多盲可在打乱列表中设置尝试数量（2–100 个），每 10 分钟报时一次，满 60 分钟自动停表。多盲和观察报时可分别开关，在「语音报时」中统一选择和试听男声、女声。停表后填写成功还原数，成绩和全部打乱一起保存。不同尝试数量可以共用一个分组。统计页可将分组摘要和前 12 名成绩一起分享为图片。

[了解 iOS App](https://github.com/deweyou/cubegin/blob/main/apps/ios/README_ZH.md)

Cubegin 官网的中英文首页均提供 App Store 下载链接，并在受支持的 Apple 设备上通过 Safari 显示 Smart App Banner。iPhone 界面预览跟随网站的浅色或深色主题。

打开官网导航中的 **公式**，可查看三阶 CFOP 的 119 个案例及识别图。

## 魔方引擎

日常练习可用 Rust 的 `random_event_algorithm` 或 Swift、Kotlin 的 `randomEventAlgorithm` 生成随机打乱。需要复现测试时可使用带种子的接口。

Rust 引擎提供标准打乱、训练打乱、完整求解和辅助求解、SVG 展开图与 3D 转动回放。Roux 第一块支持固定底色，分别求出四个相邻侧面的解法。应用可通过 Swift、Kotlin 或 Web/WASM 使用这些能力。打开官网导航中的 **Playground** 即可试用 Web SDK。

「打乱生成」生成打乱并显示最终状态展开图。「魔方渲染」通过 Web SDK 的 `cubegin/render` 支持魔表的 3D 预览和打乱回放，也支持为贴纸类魔方设置起始朝向和逐面配色，可将当前画面下载为透明或自选背景色的 PNG，也可在支持录制的浏览器中下载完整公式回放。

[Swift SDK](https://github.com/deweyou/cubegin/blob/main/sdk/swift/README_ZH.md) · [Android SDK](https://github.com/deweyou/cubegin/blob/main/sdk/android/README_ZH.md) · [Web SDK](https://github.com/deweyou/cubegin/blob/main/sdk/web/README_ZH.md)

[开发指南](https://github.com/deweyou/cubegin/blob/main/DEVELOPMENT.md) · [GPL-3.0-only](https://github.com/deweyou/cubegin/blob/main/LICENSE)
