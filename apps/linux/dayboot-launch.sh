#!/usr/bin/env bash
set -euo pipefail

# DayBoot launcher for Linux desktops (Wayland/X11) and Raspberry Pi desktops.
# Usage: dayboot-launch.sh [--kiosk] [--hub https://pi.tailnet:41777] [--port 41777]

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
CLI="$ROOT_DIR/packages/dayboot-mcp/src/cli.mjs"
KIOSK=0
HUB_URL=""
PORT=41777

while [[ $# -gt 0 ]]; do
  case "$1" in
    --kiosk) KIOSK=1; shift ;;
    --hub) HUB_URL="${2:-}"; shift 2 ;;
    --port) PORT="${2:-41777}"; shift 2 ;;
    *) shift ;;
  esac
done

if [[ -z "$HUB_URL" ]]; then
  HUB_URL="http://127.0.0.1:${PORT}"
  if ! curl -sf "${HUB_URL}/api/health" >/dev/null 2>&1; then
    nohup node "$CLI" serve --host 127.0.0.1 --port "$PORT" >/tmp/dayboot-hub.log 2>&1 &
    sleep 0.6
  fi
fi

TARGET_URL="${HUB_URL}/?view=boot"

find_browser() {
  for bin in chromium chromium-browser google-chrome brave-browser microsoft-edge; do
    if command -v "$bin" >/dev/null 2>&1; then
      echo "$bin"
      return 0
    fi
  done
  return 1
}

if BROWSER="$(find_browser)"; then
  if [[ "$KIOSK" -eq 1 ]]; then
    exec "$BROWSER" --kiosk --noerrdialogs --disable-infobars --disable-session-crashed-bubble "$TARGET_URL"
  else
    exec "$BROWSER" --app="$TARGET_URL"
  fi
elif command -v xdg-open >/dev/null 2>&1; then
  exec xdg-open "$TARGET_URL"
else
  echo "DayBoot Hub is running at $TARGET_URL"
fi
