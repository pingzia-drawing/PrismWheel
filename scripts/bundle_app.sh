#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP_NAME="PrismWheel"
BUNDLE_ID="${BUNDLE_ID:-com.prismwheel.app}"
VERSION="${VERSION:-0.1.0}"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"

echo "==> Building ${APP_NAME} (${CONFIG}) via SwiftPM..."
cd "$ROOT_DIR"
swift build --disable-sandbox -c "$CONFIG"

BIN_PATH="$(swift build --disable-sandbox -c "$CONFIG" --show-bin-path)/PrismWheelApp"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: executable not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"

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
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleDisplayName</key>
  <string>${APP_NAME}</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>1</string>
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

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "PrismWheel Local Dev"; then
    SIGN_IDENTITY="PrismWheel Local Dev"
  else
    SIGN_IDENTITY="-"
  fi
fi

echo "==> Signing ${APP_BUNDLE} with identity: ${SIGN_IDENTITY}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  codesign --force --deep --sign - "$APP_BUNDLE"
else
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi

echo "==> Done! Launch with:"
echo "    open \"$APP_BUNDLE\""
