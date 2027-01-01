#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="DayBoot"
APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

MODULE_CACHE="${CLANG_MODULE_CACHE_PATH:-/tmp/dayboot-clang-cache}"
mkdir -p "$MODULE_CACHE"

echo "Building ${APP_NAME} (release)..."
cd "$ROOT_DIR"
CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swift build -c release \
  --disable-sandbox \
  --cache-path /tmp/dayboot-swiftpm-cache \
  --config-path /tmp/dayboot-swiftpm-config \
  --security-path /tmp/dayboot-swiftpm-security

BIN_DIR="$(CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swift build -c release --disable-sandbox --cache-path /tmp/dayboot-swiftpm-cache --config-path /tmp/dayboot-swiftpm-config --security-path /tmp/dayboot-swiftpm-security --show-bin-path)"
BIN_PATH="$BIN_DIR/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: compiled binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "Packaging ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS" "$RESOURCES"
cp "$BIN_PATH" "$MACOS/${APP_NAME}"
chmod +x "$MACOS/${APP_NAME}"

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
  cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES/AppIcon.icns"
fi

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>DayBoot</string>
  <key>CFBundleIdentifier</key>
  <string>com.dayboot.app</string>
  <key>CFBundleName</key>
  <string>DayBoot</string>
  <key>CFBundleDisplayName</key>
  <string>DayBoot</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <false/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSRemindersFullAccessUsageDescription</key>
  <string>DayBoot reads due reminders from the list you choose so it can suggest them in your morning dump. It never changes them.</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "Built: $APP_BUNDLE"
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true
fi
