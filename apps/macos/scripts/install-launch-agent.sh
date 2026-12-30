#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/build/DayBoot.app"
DEST_APP="/Applications/DayBoot.app"
PLIST_PATH="$HOME/Library/LaunchAgents/com.dayboot.app.plist"

if [[ ! -d "$APP_BUNDLE" ]]; then
  "$ROOT_DIR/scripts/build-app.sh"
fi

TARGET_APP="$APP_BUNDLE"
if [[ -w "/Applications" ]]; then
  echo "Installing to $DEST_APP..."
  rm -rf "$DEST_APP"
  cp -R "$APP_BUNDLE" "$DEST_APP"
  TARGET_APP="$DEST_APP"
fi

mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST_PATH" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.dayboot.app</string>
  <key>ProgramArguments</key>
  <array>
    <string>${TARGET_APP}/Contents/MacOS/DayBoot</string>
    <string>--background</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <false/>
</dict>
</plist>
PLIST

# Stop any older running copies before starting the installed LaunchAgent copy
pkill -f "DayBoot.app/Contents/MacOS/DayBoot" >/dev/null 2>&1 || true
launchctl bootout "gui/$(id -u)/com.dayboot.app" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH"

echo "DayBoot LaunchAgent installed and loaded from: $TARGET_APP"
