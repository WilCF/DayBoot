#!/usr/bin/env bash
set -euo pipefail
sudo systemctl disable --now dayboot-hub.service >/dev/null 2>&1 || true
sudo rm -f /etc/systemd/system/dayboot-hub.service
sudo systemctl daemon-reload >/dev/null 2>&1 || true
rm -f "$HOME/.config/autostart/dayboot-kiosk.desktop"
echo "Removed DayBoot Pi hub service and kiosk autostart."
