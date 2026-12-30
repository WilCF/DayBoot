#!/usr/bin/env bash
set -euo pipefail

PLIST_PATH="$HOME/Library/LaunchAgents/com.dayboot.app.plist"
launchctl bootout "gui/$(id -u)/com.dayboot.app" >/dev/null 2>&1 || true
rm -f "$PLIST_PATH"
echo "DayBoot LaunchAgent removed."
