#!/usr/bin/env bash
set -euo pipefail

# Dedicated Raspberry Pi Desk Terminal Kiosk launcher (Pi 3/4/5, Zero 2 W w/ screen).
HUB_URL="${1:-http://127.0.0.1:41777}"
for i in $(seq 1 20); do
  if curl -sf "${HUB_URL}/api/health" >/dev/null 2>&1; then break; fi
  sleep 0.5
done

if command -v chromium >/dev/null 2>&1; then
  BROWSER="chromium"
elif command -v chromium-browser >/dev/null 2>&1; then
  BROWSER="chromium-browser"
else
  echo "Install Chromium first: sudo apt install -y chromium" >&2
  exit 1
fi

exec "$BROWSER" --kiosk --noerrdialogs --disable-infobars --disable-session-crashed-bubble --check-for-update-interval=31536000 "${HUB_URL}/?view=boot"
