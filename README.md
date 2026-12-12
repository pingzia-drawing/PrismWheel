<p align="center">
  <img src="Assets/AppIcon_1024.png" width="128" height="128" alt="PrismWheel App Icon" />
</p>

<h1 align="center">PrismWheel</h1>

<p align="center">
  <strong>macOS 原生 Liquid Glass 效率轮盘（Marking Menu）</strong><br/>
  纯原生 Swift 6 + SwiftUI + AppKit 构建 · 零第三方依赖 · 安装包仅 ~3 MB
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20(Liquid%20Glass%20on%2026%2B)-0071E3?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Arch-Universal%20(Apple%20Silicon%20%2B%20Intel)-34C759?style=flat-square" alt="Universal Binary" />
  <img src="https://img.shields.io/badge/Swift-6.2-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.2" />
  <img src="https://img.shields.io/badge/License-MIT-5856D6?style=flat-square" alt="MIT License" />
</p>

---

**PrismWheel** 是一款面向 macOS 的零延迟径向轮盘菜单（Marking Menu）效率工具。  
无需死记快捷键或层层点击顶部菜单：默认**长按 `⌘ Command` 0.5 秒**（或鼠标中键 / 侧键 / 自定义热键），在光标位置瞬间唤起三层同心液态玻璃轮盘，朝目标方向一划松手即执行。

## 核心特性

- **原生 Liquid Glass 视觉体验**：macOS 26+ 使用公开原生 API（`GlassEffectContainer` + `.glassEffect()` + `.glassEffectID()`），自动兼容 macOS 14–15 细腻毛玻璃材质；自动响应浅/深色模式、降低透明度与减少动态效果。
- **三层同心轮盘与方向盲操**：支持 1 级主轮盘 + 2/3 级弯月弧带嵌套分组；中心取消死区、`±4°` 角度滞回防抖、屏幕边缘逻辑原点防误触，同时支持「按住-滑动-松开」与「轻点切换」两种触发模式。
- **场景感知自动切换**：根据当前前台应用 `bundleIdentifier` 自动切换专属轮盘（访达智能识别桌面与选中文件，桌面不误触发文档盘），内置 9 套开箱即用的效率预设（全局、浏览器、设计师、开发者、办公文档、科研写作等）。
- **无焦点悬浮与高频动作引擎**：采用 `NonActivatingPanel` 不抢夺前台焦点，全屏 Space 可见。内置：
  - 智能窗口分屏与居中（左/右/上/下/四角/最大化/还原）
  - 模拟快捷键（`.privateState` 防串键 + 修饰键自动清理）
  - 应用快速拉起/唤醒最小化窗口、打开文件与目录、带 `{selection}` / `{clipboard}` 模板的网址打开
  - 文本片段一键插入与剪贴板事务自动还原
  - Apple Vision 离线 OCR 截屏识字、访达选中图片批量格式转换、Word 学术规范一键排版、PDF 导出与 ZIP 归档
  - Chrome 扩展指令桥接联动
- **内置可视化轮盘编排器**：支持扇区拖拽排序、2/3 级分组增删、50 步撤销/重做（`⌘Z` / `⇧⌘Z`）、SF Symbols / Emoji / SVG / App 图标自定义、纯 JSON 社区模板一键导入导出（带高危脚本本地安全扫描）以及 `os_signpost` 延迟诊断。

## 下载与安装

前往 **[GitHub Releases](https://github.com/pingzia-drawing/PrismWheel/releases/latest)** 下载最新安装包：

- `PrismWheel-v1.0.0-macOS-Universal.dmg`（推荐，拖入 `Applications` 即可）
- `PrismWheel-v1.0.0-macOS-Universal.zip`

> **系统要求**：macOS 14.0 (Sonoma) 及以上，原生支持 Apple Silicon (M1–M4) 与 Intel Mac。

### 首次打开提示“无法验证开发者 / 已损坏”怎么办？

由于个人独立开发暂未接入 Apple Developer 公证（Notarization），首次从网络下载打开时 macOS Gatekeeper 会拦截。任选其一放行即可（仅首次需要）：

1. **终端一行命令（推荐）**：
   ```bash
   xattr -cr /Applications/PrismWheel.app
   ```
2. **系统设置图形化放行**：先双击一次 PrismWheel → 打开「系统设置 → 隐私与安全性 → 安全性」→ 点击右侧「仍要打开」。

### 必开系统权限

首次启动后，点击顶部菜单栏 PrismWheel 图标，按「权限与诊断」引导在「系统设置 → 隐私与安全性」中勾选：

1. **辅助功能（Accessibility）**：用于注入快捷键、窗口分屏与读取访达选中状态。
2. **输入监控（Input Monitoring）**：用于监听长按 `⌘ Command` 0.5 秒或鼠标侧键唤起。

## 从源码构建与测试

需安装 Xcode Command Line Tools（Swift 6.2+，macOS 14.0+）：

```bash
# 1. 运行 PrismWheelCore 单元测试（几何、滞回、上下文路由、安全审计、JSON 存储等）
./scripts/run_tests.sh

# 2. 编译并打包为独立 PrismWheel.app
./scripts/bundle_app.sh release
open build/PrismWheel.app

# 3. 打包 Universal（arm64 + x86_64）分发版 .dmg 与 .zip
./scripts/package_release.sh
```

> **提示**：本地开发反复重编时，可执行 `./scripts/setup_dev_cert.sh` 创建本地自签名证书（`PrismWheel Local Dev`），避免每次重编后重复授予 macOS 辅助功能权限。

## 目录结构

```text
PrismWheel/
├── Package.swift                  # Swift 6 Package 清单（零外部依赖）
├── Sources/
│   ├── PrismWheelCore/            # 纯逻辑核心（几何、状态机、上下文路由、预设、存储与安全校验）
│   └── PrismWheelApp/             # SwiftUI + AppKit 悬浮轮盘、编排器与动作执行引擎
├── Tests/PrismWheelCoreTests/     # 核心单元测试
├── Assets/                        # 应用图标资源
├── docs/                          # 架构规范、开源调研与社区模板仓库规范
└── scripts/                       # 构建、测试、签名与 Universal DMG/ZIP 打包脚本
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
