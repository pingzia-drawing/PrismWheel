#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="PrismWheel"
BUNDLE_ID="${BUNDLE_ID:-com.prismwheel.app}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
DIST_DIR="$ROOT_DIR/dist"
STAGE_DIR="$DIST_DIR/dmg_stage"
APP_BUNDLE="$STAGE_DIR/${APP_NAME}.app"
DMG_PATH="$DIST_DIR/${APP_NAME}-v${VERSION}-macOS-Universal.dmg"
ZIP_PATH="$DIST_DIR/${APP_NAME}-v${VERSION}-macOS-Universal.zip"

echo "==> [1/5] Building Universal Binary (arm64 + x86_64, macOS 14.0+)..."
cd "$ROOT_DIR"
swift build --disable-sandbox -c release --arch arm64 --arch x86_64

BIN_PATH="$(swift build --disable-sandbox -c release --arch arm64 --arch x86_64 --show-bin-path)/PrismWheelApp"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: Universal binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> [2/5] Assembling distributable ${APP_NAME}.app..."
rm -rf "$STAGE_DIR" "$DMG_PATH" "$ZIP_PATH"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
strip -x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}" || true

ICON_ICNS="$ROOT_DIR/Assets/AppIcon.icns"
if [[ -f "$ICON_ICNS" ]]; then
  cp "$ICON_ICNS" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>${APP_NAME}</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>PrismWheel 需要与访达及办公应用通信，用于读取当前选中文件并执行批量格式转换、Word 排版与 PDF 导出等效率操作。</string>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 PrismWheel. All rights reserved.</string>
</dict>
</plist>
EOF

# Clean any stray quarantine / Finder attributes before signing
xattr -cr "$APP_BUNDLE" 2>/dev/null || true

# Use Developer ID if provided via env var; otherwise standard ad-hoc signing for indie sharing
DIST_SIGN_IDENTITY="${DIST_SIGN_IDENTITY:--}"
echo "==> [3/5] Code signing with identity: ${DIST_SIGN_IDENTITY}"
if [[ "$DIST_SIGN_IDENTITY" == "-" ]]; then
  codesign --force --deep --sign - "$APP_BUNDLE"
else
  codesign --force --deep --options runtime --timestamp --sign "$DIST_SIGN_IDENTITY" "$APP_BUNDLE"
fi
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> [4/5] Writing installation & Gatekeeper guide..."
ln -s /Applications "$STAGE_DIR/Applications"

cat > "$STAGE_DIR/安装与首次打开说明.txt" <<'EOF'
PrismWheel · macOS 液态玻璃效率轮盘（Universal 通用版）
适用系统：macOS 14 (Sonoma) / 15 (Sequoia) / 26+ (Tahoe 原生 Liquid Glass)
适用芯片：Apple Silicon (M1/M2/M3/M4) 及 Intel Mac

==================================================
一、安装步骤（10 秒搞定）
==================================================
1. 将「PrismWheel.app」拖入旁边的「Applications（应用程序）」文件夹；
2. 打开「应用程序」，双击启动 PrismWheel；
3. 启动后程序会常驻在屏幕顶部菜单栏（无 Dock 图标），点击菜单栏轮盘图标即可打开「轮盘编排器与设置」。

==================================================
二、首次打开如遇“无法验证开发者 / 已损坏”提示
==================================================
由于本软件为个人独立开发，暂未购买每年 $99 的苹果开发者公证账号，首次从网络/微信下载后，macOS 安全机制会拦截打开。任选下面一种方法放行即可（仅首次需要）：

【方法 1（图形界面，最简单）】
1. 先双击一次 PrismWheel，弹出提示后点击「完成 / 取消」；
2. 打开「系统设置」→「隐私与安全性」→ 往下滚动到「安全性」；
3. 会看到“已阻止使用 PrismWheel”，点击右侧「仍要打开」并输入开机密码即可。

【方法 2（终端一行命令，1 秒解决）】
打开「终端（Terminal）」，粘贴下面这行命令并回车，然后重新双击 PrismWheel：

    xattr -cr /Applications/PrismWheel.app

==================================================
三、必开权限（否则无法长按呼出或分屏）
==================================================
首次启动后，请按引导在「系统设置 → 隐私与安全性」中勾选 PrismWheel：
1.「辅助功能（Accessibility）」：用于响应全局快捷键、注入快捷操作与智能分屏；
2.「输入监控（Input Monitoring）」：用于检测长按 Command 0.5 秒 / 鼠标侧键呼出。

默认呼出方式：长按 ⌘（Command）0.5 秒，滑动到目标扇区后松手即执行！
EOF

echo "==> [5/5] Creating DMG and ZIP packages..."
hdiutil create \
  -volname "PrismWheel v${VERSION}" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

# Create a clean ZIP package (without the /Applications symlink inside ZIP)
ZIP_STAGE="$DIST_DIR/zip_stage/PrismWheel-v${VERSION}"
rm -rf "$DIST_DIR/zip_stage"
mkdir -p "$ZIP_STAGE"
ditto "$APP_BUNDLE" "$ZIP_STAGE/${APP_NAME}.app"
cp "$STAGE_DIR/安装与首次打开说明.txt" "$ZIP_STAGE/安装与首次打开说明.txt"
ditto -c -k --sequesterRsrc --keepParent "$ZIP_STAGE" "$ZIP_PATH"

rm -rf "$STAGE_DIR" "$DIST_DIR/zip_stage"

echo ""
echo "==> Release packages ready:"
ls -lh "$DMG_PATH" "$ZIP_PATH"
shasum -a 256 "$DMG_PATH" "$ZIP_PATH"
