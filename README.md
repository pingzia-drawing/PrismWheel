<p align="center">
  <img src="Assets/AppIcon_1024.png" width="128" height="128" alt="PrismWheel App Icon" />
</p>

<h1 align="center">PrismWheel</h1>

<p align="center">
  <strong>Native Liquid Glass Radial Efficiency Wheel (Marking Menu) for macOS &amp; Windows</strong><br/>
  Pure Native Swift 6 (macOS) &amp; .NET 8 WPF/Win32 (Windows) · Zero Electron Bloat · Bilingual UI (English / 简体中文)
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <a href="https://pingzia-drawing.github.io/PrismWheel/"><img src="https://img.shields.io/badge/Website-Live%20Demo-0071E3?style=flat-square&logo=safari&logoColor=white" alt="Official Website" /></a>
  <a href="https://github.com/pingzia-drawing/PrismWheel/releases/latest"><img src="https://img.shields.io/github/v/release/pingzia-drawing/PrismWheel?style=flat-square&color=34C759&label=Release" alt="Latest Release" /></a>
  <a href="https://github.com/pingzia-drawing/PrismWheel/actions/workflows/ci.yml"><img src="https://github.com/pingzia-drawing/PrismWheel/actions/workflows/ci.yml/badge.svg" alt="CI Status" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20(Liquid%20Glass%20on%2026%2B)-1D1D1F?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20(x64%20Portable)-0078D4?style=flat-square&logo=windows&logoColor=white" alt="Windows 10/11" />
  <img src="https://img.shields.io/badge/License-MIT-F05138?style=flat-square" alt="MIT License" />
</p>

<p align="center">
  <a href="https://pingzia-drawing.github.io/PrismWheel/"><strong>🌐 Official Website (Interactive Demo &amp; 38s Film)</strong></a> ·
  <a href="https://github.com/pingzia-drawing/PrismWheel/releases/latest"><strong>⬇️ Download for macOS &amp; Windows</strong></a>
</p>

---

<p align="center">
  <img src="docs/media/demo-3ring.gif" width="860" alt="PrismWheel 3-Ring Concentric Liquid Glass Wheel Demo" />
</p>

**PrismWheel** is a zero-latency radial marking menu built natively for **macOS** and **Windows**.  
Stop memorizing dozens of cryptic hotkeys or hunting through nested menu bars: simply **hold `⌘ Command` (macOS) or `Alt` (Windows) for 0.5s** — or press a mouse middle/side button — flick toward any slice across up to **3 concentric rings**, and release to trigger instantly.

## Visual Showcase

<p align="center">
  <img src="docs/media/demo-workflow.gif" width="860" alt="Smart Window Tiling & Academic Word Formatting Demo" />
</p>

| Visual Wheel Editor (Native App UI) | App-Aware Automatic Context Switching |
| :---: | :---: |
| ![Visual Wheel Editor](docs/media/shot-editor.jpg) | ![App-Aware Context Switching](docs/media/shot-context.png) |

| 3-Ring Concentric Arcs & Safe Corridor | Academic Word Formatter & Batch Office Engine |
| :---: | :---: |
| ![3-Ring Concentric Arcs](docs/media/shot-3ring.png) | ![Office Automation Engine](docs/media/shot-office.png) |

## Key Features

- **Cross-Platform Native Performance**:
  - **macOS (`Sources/`)**: Pure **Swift 6 + SwiftUI + AppKit** (~3 MB Universal binary for Apple Silicon & Intel). Uses official macOS 26 **Liquid Glass** APIs (`GlassEffectContainer`, `.glassEffect()`, `.glassEffectID()`) with automatic frosted-glass fallback on macOS 14–15.
  - **Windows (`windows/`)**: Pure **.NET 8 WPF + Win32** (`WH_KEYBOARD_LL` / `WH_MOUSE_LL`, `WS_EX_NOACTIVATE` layered topmost wheel, `SendInput`, `SetWindowPos`) shipped as a zero-install portable x64 `.exe`.
- **Built-In Bilingual UI (`English` & `简体中文`)**: Switch instantaneously between **Follow System**, **English**, and **Simplified Chinese** directly from the Editor toolbar, Menu Bar / System Tray, or Settings — no restart required.
- **3-Ring Concentric Marking Menu**: Supports Level-1 radial slices plus Level-2 & Level-3 crescent submenu arcs, center cancel dead zone, `±4°` angular hysteresis anti-jitter, Safe Steering Corridor parent lock, screen-edge clamping, and both **Hold-and-Release** and **Tap-and-Click** modes.
- **App-Aware Context Switching**: Automatically swaps wheels based on the frontmost app (`bundleIdentifier` on macOS, process name on Windows) while intelligently ignoring Desktop surfaces so Finder/Explorer wheels never misfire on the Desktop.
- **Non-Activating Focus-Safe Action Engine**:
  - **Window Tiling**: Snap Left / Right / Top / Bottom / Center 80% / Maximize / Restore without stealing focus.
  - **Keyboard Shortcut Injection & App Switching**: Clean modifier handling and automatic un-minimizing of already-running app windows.
  - **Text Snippets & Clipboard Cleaner**: Paste reusable snippets with automatic clipboard restore; clean PDF CJK/English line breaks, normalize spacing, or format Markdown quotes.
  - **App Network Blocker**: Block or restore internet access per app from the dedicated **Network** tab or a single wheel flick — powered by native **Windows Defender Firewall** (outbound + inbound rules) on Windows and **Offline Sandbox (`deny network*`) + System Firewall** on macOS.
  - **macOS Power Workflows**: Apple Vision offline screenshot OCR, batch Finder image conversion (JPG/PNG/WebP/HEIC), one-click Word academic formatting, PDF merge/compress, and Chrome extension bridge.
- **Visual Wheel Editor & JSON Templates**: Drag-to-reorder slices, 50-step Undo/Redo, icon/color customization, pure JSON import/export with local shell-command security scanning.

## Download & Installation

Grab the latest builds from **[GitHub Releases](https://github.com/pingzia-drawing/PrismWheel/releases/latest)**:

| Platform | Package | Requirements |
| :--- | :--- | :--- |
| **macOS** | `PrismWheel-v1.3.0-macOS-Universal.dmg` (or `.zip`) | macOS 14.0+ (Apple Silicon M1–M4 & Intel; Liquid Glass on macOS 26+) |
| **Windows** | `PrismWheel-v1.3.0-Windows-x64-Portable.zip` | Windows 10 / 11 (x64, self-contained single-file `.exe`, no runtime needed) |

### First-Launch Security Notes

Because PrismWheel is an independent open-source project without paid Apple Notarization or Windows EV code-signing certificates yet:

- **macOS (Gatekeeper)**: Drag `PrismWheel.app` to `Applications`. If macOS says the developer cannot be verified, run once in Terminal:
  ```bash
  xattr -cr /Applications/PrismWheel.app
  ```
  Then grant **Accessibility** and **Input Monitoring** in *System Settings → Privacy & Security*.
- **Windows (SmartScreen)**: Unzip `PrismWheel-v1.1.0-Windows-x64-Portable.zip` and double-click `PrismWheel.exe`. If SmartScreen appears, click **More info → Run anyway**. PrismWheel runs quietly in the System Tray (bottom-right).

## Build from Source

### macOS (Swift 6.2+ / macOS 14.0+)

```bash
# Run core unit tests (19 tests)
./scripts/run_tests.sh

# Build & bundle local PrismWheel.app
./scripts/bundle_app.sh release
open build/PrismWheel.app

# Package Universal (arm64 + x86_64) DMG & ZIP
./scripts/package_release.sh
```

### Windows (.NET 8 SDK / Windows 10 or 11)

```powershell
# Run core unit tests
dotnet test windows/PrismWheel.Core.Tests/PrismWheel.Core.Tests.csproj -c Release

# Build & run WPF app
dotnet run --project windows/PrismWheel.App/PrismWheel.App.csproj

# Publish self-contained single-file portable PrismWheel.exe (win-x64)
dotnet publish windows/PrismWheel.App/PrismWheel.App.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o dist/win-x64
```

## Project Structure

```text
PrismWheel/
├── .github/workflows/             # Cross-platform CI (macOS + Windows), Automated Release & GitHub Pages
├── Package.swift                  # macOS Swift 6 Package manifest (zero dependencies)
├── Sources/
│   ├── PrismWheelCore/            # Pure Swift core (geometry, state machine, L10n, router, presets, store)
│   └── PrismWheelApp/             # SwiftUI + AppKit Liquid Glass wheel, editor & action engine
├── Tests/PrismWheelCoreTests/     # macOS Swift Testing suite
├── windows/
│   ├── PrismWheel.sln             # Windows .NET 8 solution
│   ├── PrismWheel.Core/           # Shared C# geometry, L10n, router, text cleaner & JSON store
│   ├── PrismWheel.Core.Tests/     # xUnit test suite
│   └── PrismWheel.App/            # Native WPF + Win32 global hook, 3-ring overlay & visual editor
├── Assets/                        # App Icon resources
├── docs/                          # Demo GIFs/screenshots, architecture notes & community template index
├── scripts/                       # macOS build, test, signing & Universal DMG/ZIP packaging scripts
└── web/                           # Official bilingual landing page (deployed to GitHub Pages)
```

## License

Released under the [MIT License](LICENSE).
