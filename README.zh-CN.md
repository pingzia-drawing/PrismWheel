<p align="center">
  <img src="Assets/AppIcon_1024.png" width="128" height="128" alt="PrismWheel App Icon" />
</p>

<h1 align="center">PrismWheel</h1>

<p align="center">
  <strong>macOS &amp; Windows 原生液态玻璃效率轮盘（Marking Menu）</strong><br/>
  macOS 纯原生 Swift 6 + SwiftUI · Windows 纯原生 .NET 8 WPF + Win32 · 内置简体中文 / English 双语
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <a href="https://pingzia-drawing.github.io/PrismWheel/"><img src="https://img.shields.io/badge/官方网站-在线体验-0071E3?style=flat-square&logo=safari&logoColor=white" alt="Official Website" /></a>
  <a href="https://github.com/pingzia-drawing/PrismWheel/releases/latest"><img src="https://img.shields.io/github/v/release/pingzia-drawing/PrismWheel?style=flat-square&color=34C759&label=Release" alt="Latest Release" /></a>
  <a href="https://github.com/pingzia-drawing/PrismWheel/actions/workflows/ci.yml"><img src="https://github.com/pingzia-drawing/PrismWheel/actions/workflows/ci.yml/badge.svg" alt="CI Status" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20(Liquid%20Glass%20on%2026%2B)-1D1D1F?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20(x64%20绿色版)-0078D4?style=flat-square&logo=windows&logoColor=white" alt="Windows 10/11" />
  <img src="https://img.shields.io/badge/License-MIT-F05138?style=flat-square" alt="MIT License" />
</p>

<p align="center">
  <a href="https://pingzia-drawing.github.io/PrismWheel/"><strong>🌐 访问官网（含交互式轮盘体验 &amp; 38s 宣传片）</strong></a> ·
  <a href="https://github.com/pingzia-drawing/PrismWheel/releases/latest"><strong>⬇️ 下载 macOS / Windows 安装包</strong></a>
</p>

---

<p align="center">
  <img src="docs/media/demo-3ring.gif" width="860" alt="PrismWheel 三层同心液态玻璃轮盘演示" />
</p>

**PrismWheel** 是一款面向 **macOS 与 Windows** 的零延迟径向轮盘菜单（Marking Menu）效率工具。  
无需死记快捷键或层层点击顶部菜单：默认**长按 `⌘ Command`（macOS）或 `Alt`（Windows）约 0.5 秒**（或鼠标中键 / 侧键），在光标位置瞬间唤起三层同心液态玻璃轮盘，朝目标方向一划松手即执行。

## 效果预览

<p align="center">
  <img src="docs/media/demo-workflow.gif" width="860" alt="智能窗口分屏与 Word 学术一键排版演示" />
</p>

| 可视化轮盘编排器（真实应用界面） | 场景感知自动切换轮盘 |
| :---: | :---: |
| ![可视化轮盘编排器](docs/media/shot-editor.jpg) | ![场景感知自动切换](docs/media/shot-context.png) |

| 三层同心弧带盲操 | Word 学术排版与办公批量引擎 |
| :---: | :---: |
| ![三层同心弧带](docs/media/shot-3ring.png) | ![Word 学术排版与办公批量引擎](docs/media/shot-office.png) |

## 核心特性

- **双平台纯原生架构（告别 Electron 臃肿）**：
  - **macOS 版（`Sources/`）**：纯原生 **Swift 6 + SwiftUI + AppKit**（Universal 通用包仅 ~3 MB）。macOS 26+ 使用原生 **Liquid Glass** API，macOS 14–15 自动无缝回退至细腻毛玻璃。
  - **Windows 版（`windows/`）**：纯原生 **.NET 8 WPF + Win32 底层钩子**（`WH_KEYBOARD_LL` / `WH_MOUSE_LL`、`WS_EX_NOACTIVATE` 无焦点顶层透明窗口、`SendInput` 与 `SetWindowPos`），绿色单文件免安装解压即用。
- **内置简体中文 / English 双语切换**：支持「跟随系统 / 简体中文 / English」，可在编辑器顶栏、顶部菜单栏 / 系统托盘或设置页一键实时切换，无需重启。
- **三层同心轮盘与方向盲操**：支持 1 级主轮盘 + 2/3 级弯月弧带嵌套分组；中心取消死区、`±4°` 角度滞回防抖、安全走廊父级锁定、屏幕边缘防误触，支持「按住-划动-松手」和「轻点点击」两种模式。
- **场景感知自动切换**：按当前前台应用自动切换专属轮盘（macOS 识别 `bundleIdentifier`，Windows 识别进程名），桌面状态下智能回退至全局轮盘不误触发。
- **高频桌面效率引擎**：
  - **窗口快速分屏**：左/右/上/下半屏、居中 80%、最大化与还原；
  - **快捷键注入与应用唤醒**：自动清理修饰键防串键、一键拉起已运行或最小化的窗口；
  - **文本片段与剪贴板清洗**：插入常用片段自动还原剪贴板；一键去 PDF 换行、规范中英文间距、转 Markdown 引用；
  - **应用断网管控（禁止 App 联网）**：内置独立「网络管控」标签页与轮盘快捷动作 —— Windows 原生调用 **Windows Defender 防火墙**拦截出站 + 入站连接；macOS 支持 **离线沙盒断网重启（`deny network*`）+ 系统防火墙入站拦截**，并内置系统核心进程防误封保护与一键全部恢复联网；
  - **macOS 专属办公流**：Apple Vision 离线截屏 OCR、访达图片批量转格式、Word 学术规范一键排版、PDF 合订压缩及 Chrome 扩展联动。
- **可视化编排器与 JSON 模板**：拖拽排序、撤销/重做、图标配色自定义、纯 JSON 社区模板一键导入导出。

## 下载与安装

前往 **[GitHub Releases](https://github.com/pingzia-drawing/PrismWheel/releases/latest)** 下载对应系统版本：

| 平台 | 安装包 | 系统要求 |
| :--- | :--- | :--- |
| **macOS** | `PrismWheel-v1.3.0-macOS-Universal.dmg`（或 `.zip`） | macOS 14.0+（Apple Silicon M1–M4 与 Intel 通用，macOS 26+ 原生液态玻璃） |
| **Windows** | `PrismWheel-v1.3.0-Windows-x64-Portable.zip` | Windows 10 / 11（64 位绿色免安装版，无需额外安装 .NET 运行库） |

### 首次打开放行说明

由于个人开源项目暂未购买付费签名公证证书，首次从网络下载可能会遇到系统安全提示（仅首次需要）：

- **macOS**：将 `PrismWheel.app` 拖入 `Applications` 后，如提示“无法验证开发者 / 已损坏”，在终端执行一行命令即可放行：
  ```bash
  xattr -cr /Applications/PrismWheel.app
  ```
  首次启动后在「系统设置 → 隐私与安全性」中勾选 **辅助功能** 与 **输入监控**。
- **Windows**：解压 `PrismWheel-v1.1.0-Windows-x64-Portable.zip` 后双击 `PrismWheel.exe`。如出现 Windows SmartScreen 蓝色提示框，点击 **「更多信息」→「仍要运行」**。软件常驻右下角系统托盘，右键或双击托盘图标即可打开可视化编排器与切换中英文。

## 从源码构建与测试

### macOS（Swift 6.2+）

```bash
./scripts/run_tests.sh
./scripts/bundle_app.sh release
./scripts/package_release.sh
```

### Windows（.NET 8 SDK）

```powershell
dotnet test windows/PrismWheel.Core.Tests/PrismWheel.Core.Tests.csproj -c Release
dotnet run --project windows/PrismWheel.App/PrismWheel.App.csproj
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
