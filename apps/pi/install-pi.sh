#!/usr/bin/env bash
set -euo pipefail

# Installs DayBoot as an always-on Hub systemd service on Raspberry Pi (or headless Linux).
# Generates a random Bearer token stored chmod 600 in ~/.config/dayboot/hub.env.
# Optional: --kiosk installs desktop autostart for a Pi touchscreen.

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(eval echo "~$TARGET_USER")"
CONFIG_DIR="$TARGET_HOME/.config/dayboot"
ENV_FILE="$CONFIG_DIR/hub.env"
DATA_DIR="$TARGET_HOME/.local/share/dayboot"
NODE_BIN="$(command -v node || true)"
KIOSK=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --kiosk) KIOSK=1; shift ;;
    *) shift ;;
  esac
done

if [[ -z "$NODE_BIN" ]]; then
  echo "Node.js 20+ is required. On Raspberry Pi OS: curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash - && sudo apt install -y nodejs" >&2
  exit 1
fi

mkdir -p "$CONFIG_DIR" "$DATA_DIR"
chmod 700 "$CONFIG_DIR"

if [[ ! -f "$ENV_FILE" ]]; then
  TOKEN="$("$NODE_BIN" -e 'console.log(require("crypto").randomBytes(24).toString("hex"))')"
  cat > "$ENV_FILE" <<ENV
DAYBOOT_DIR=${DATA_DIR}
DAYBOOT_TOKEN=${TOKEN}
DAYBOOT_PORT=41777
ENV
  chmod 600 "$ENV_FILE"
  echo "Generated Hub token file (chmod 600): $ENV_FILE"
else
  echo "Keeping existing Hub env file: $ENV_FILE"
fi

UNIT_TMP="$(mktemp)"
sed -e "s|@USER@|${TARGET_USER}|g" \
    -e "s|@ENV_FILE@|${ENV_FILE}|g" \
    -e "s|@NODE_BIN@|${NODE_BIN}|g" \
    -e "s|@REPO_ROOT@|${ROOT_DIR}|g" \
    -e "s|@DATA_DIR@|${DATA_DIR}|g" \
    "$ROOT_DIR/apps/pi/dayboot-hub.service" > "$UNIT_TMP"

sudo cp "$UNIT_TMP" /etc/systemd/system/dayboot-hub.service
rm -f "$UNIT_TMP"
sudo systemctl daemon-reload
sudo systemctl enable --now dayboot-hub.service

chmod +x "$ROOT_DIR/apps/pi/dayboot-kiosk.sh"
if [[ "$KIOSK" -eq 1 ]]; then
  AUTO_DIR="$TARGET_HOME/.config/autostart"
  mkdir -p "$AUTO_DIR"
  cat > "$AUTO_DIR/dayboot-kiosk.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=DayBoot Desk Kiosk
Exec=$ROOT_DIR/apps/pi/dayboot-kiosk.sh http://127.0.0.1:41777
Terminal=false
X-GNOME-Autostart-enabled=true
DESK
  echo "Installed Pi desk kiosk autostart: $AUTO_DIR/dayboot-kiosk.desktop"
fi

echo "DayBoot Hub service is active!"
echo "Local URL: http://$(hostname).local:41777"
echo "Read your Bearer token locally with: grep DAYBOOT_TOKEN $ENV_FILE"
