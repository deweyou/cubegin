# Cubegin Web SDK

[![English](https://img.shields.io/badge/English-blue)](https://github.com/deweyou/cubegin/blob/main/sdk/web/README.md) [![中文](https://img.shields.io/badge/%E4%B8%AD%E6%96%87-blue)](https://github.com/deweyou/cubegin/blob/main/sdk/web/README_ZH.md)

Web/WASM 包名为 `cubegin`，提供 18 类标准项目、94 类训练、完整求解、20 种辅助求解、最少步校验、SVG 展开图以及 3D 几何和 SVG 回放帧。许可证为 GPL-3.0-only。新版 API 与旧 TypeScript 包不兼容。

二、三、四阶魔方、Pyraminx、Skewb、Square-1 和 FTO 支持完整求解。Clock 使用逆公式，五至七阶和 Megaminx 暂无完整求解。打乱未获得 WCA 认证。

用 `eventCatalog`、`typeCatalog`、`trainingCases` 和 `assistMethods` 查询 ID。 `playerFrame` 返回平台无关的拼块几何，`playerSvg` 返回投影后的帧，可传入相对默认视角的弧度偏移。界面和控件由接入方提供。

官网的 **打乱调试台** 生成打乱和最终状态展开图。**渲染调试台** 通过 Web SDK 的 `cubegin/render` 入口展示静态位置和 Three.js 打乱动画。

[开发指南](https://github.com/deweyou/cubegin/blob/main/sdk/web/DEVELOPMENT.md)

`cubeDiagramSvg(facelets, focus?)` 使用回放镜头绘制三阶三视图，输入为 URFDLB 贴纸状态。
