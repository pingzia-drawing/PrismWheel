# 阶段二：GitHub 开源方案检索与合规审计报告

> **项目**：PrismWheel（macOS 26+ 原生 Liquid Glass 扇形轮盘菜单）  
> **核查日期**：2026-12-10  
> **合规红线**：仅允许直接引入 `MIT` / `Apache-2.0` / `BSD-2/3` 协议依赖；严禁复制或链接任何 `GPL` / `AGPL` 源码。

---

## 1. 开源参考仓库评估矩阵

| 类别 | 仓库 | 架构 / 语言 | License | 状态与评估结论 | 本项目采用策略 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Marking Menu 交互与数据模型** | [kando-menu/kando](https://github.com/kando-menu/kando) | TypeScript / Electron | **MIT** | 跨平台标杆，Marking Menu 几何与嵌套手势极成熟；但 Electron 内存高、无法使用 macOS 26 原生 Liquid Glass | **仅借鉴交互规范与 JSON 树思想**，用纯 Swift 6 净室实现 `PrismWheelCore` |
| **macOS 原生轮盘体验标杆** | [mrkai77/Loop](https://github.com/mrkai77/loop) | Swift / SwiftUI / AppKit | **GPL-3.0** | 12k+ Stars，按住触发键 + 鼠标/触控板方向选择的手感极佳；但 GPL-3.0 具强传染性 | **严格代码隔离（严禁参考或复制源码）**，仅作为黑盒交互体验标杆 |
| **macOS 轻量文本轮盘** | [weselski/copywheel](https://github.com/weselski/copywheel) | Swift / SwiftUI / AppKit | **MIT** | 极简原生文本片段轮盘，印证了“原生 Swift + 无焦点悬浮面板 + 剪贴板动作”路线可行性 | **仅参考架构思路**，独立构建更完整的上下文感知与剪贴板事务机制 |
| **macOS 文件拖拽轮盘** | [ImanMontajabi/Narengi](https://github.com/ImanMontajabi/Narengi) | Swift / SwiftUI / AppKit | *待商业发布前二次核验* | 纯原生无 WebView 菜单栏轮盘应用，专注 Finder 拖拽场景 | **不引入代码**，仅作 macOS 原生无 WebView 架构佐证 |
| **macOS 应用切换轮盘** | [ricky-yosh/RadialMenu](https://github.com/ricky-yosh/RadialMenu) | Swift / SwiftUI / AppKit | 个人开源声明（非标准 SPDX） | 适合演示基础径向布局，但缺少标准开源许可证与滞回/多屏防坑机制 | **不引入代码** |
| **全局热键录制组件** | [sindresorhus/KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) | Swift (SPM) | **MIT** | 生产级热键录制 UI，但主要面向标准 Carbon 组合键；本项目核心是 `Hold-and-Release` 零延迟按住释放与修饰键精准时序 | **底层触发引擎自研 `CGEventTap`**（满足按住/松开、自环标签与修饰键清零）；设置页热键录制自研轻量 SwiftUI `NSViewRepresentable` 零外部依赖 |
| **独立分发自动更新** | [sparkle-project/Sparkle](https://github.com/sparkle-project/Sparkle) | ObjC / Swift (SPM) | **MIT** | macOS 独立 DMG 分发自动更新事实标准，支持 EdDSA 签名验证 | **推荐在发布阶段（Milestone 4 / Release）按需接入**；本地开发阶段保持零外部网络依赖，确保 `swift build` / `swift test` 离线秒级编译 |

---

## 2. 阶段二架构决策结论

1. **核心层与 UI 层零第三方依赖（Zero-Dependency Core）**：
   - `PrismWheelCore` 与 `PrismWheelApp` 100% 基于 Apple 官方系统框架（`Foundation`、`AppKit`、`SwiftUI`、`CoreGraphics`、`ApplicationServices`、`OSLog`）构建，避免任何第三方库在 macOS 26/27 SDK 下的编译滞后与许可证污染。
2. **本机 SDK 实测验证（macOS 27.0 SDK / Swift 6.4）**：
   - 已通过 `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk` 实测确认以下公开 Liquid Glass API 签名可用：
     - SwiftUI：`Glass.regular` / `Glass.clear` / `.tint(_:)` / `.interactive(_:)`、`GlassEffectContainer(spacing:)`、`.glassEffect(_:in:)`、`.glassEffectID(_:in:)`、`.glassEffectUnion(id:namespace:)`
     - AppKit：`NSGlassEffectView`、`NSGlassEffectContainerView`（`API_AVAILABLE(macos(26.0))`）
   - 严禁调用任何私有变体 API（`_variant` / `_subvariant`）。
3. **工具链适配**：
   - 本机环境为 `macOS 27.2.1 (arm64)` + `Swift 6.4` + Command Line Tools（未安装完整 Xcode.app / XcodeGen）。
   - 因此采用 **SwiftPM (`Package.swift`) 作为一级构建与单测入口**（`swift test` + `swift build`），并配套 `scripts/bundle_app.sh` 直接打包可运行的 `PrismWheel.app`，同时保留可选发布脚本骨架以兼容后续 CI/Xcode 归档。
