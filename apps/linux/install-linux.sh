#!/usr/bin/env bash
set -euo pipefail

# Installs DayBoot CLI/MCP shims, XDG desktop launcher, and autostart entry on Linux.
# Options: --kiosk   --hub <url>   --no-autostart

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
BIN_DIR="$HOME/.local/bin"
APPS_DIR="$HOME/.local/share/applications"
AUTO_DIR="$HOME/.config/autostart"
ARGS=""
AUTOSTART=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --kiosk) ARGS="$ARGS --kiosk"; shift ;;
    --hub) ARGS="$ARGS --hub ${2:-}"; shift 2 ;;
    --no-autostart) AUTOSTART=0; shift ;;
    *) shift ;;
  esac
done

mkdir -p "$BIN_DIR" "$APPS_DIR"
cat > "$BIN_DIR/dayboot" <<SH
#!/usr/bin/env bash
exec node "$ROOT_DIR/packages/dayboot-mcp/src/cli.mjs" "\$@"
SH
cat > "$BIN_DIR/dayboot-mcp" <<SH
#!/usr/bin/env bash
exec node "$ROOT_DIR/packages/dayboot-mcp/src/server.mjs" "\$@"
SH
chmod +x "$BIN_DIR/dayboot" "$BIN_DIR/dayboot-mcp" "$ROOT_DIR/apps/linux/dayboot-launch.sh"

EXEC_LINE="$ROOT_DIR/apps/linux/dayboot-launch.sh${ARGS}"
sed "s|@EXEC_PATH@|${EXEC_LINE}|g" "$ROOT_DIR/apps/linux/dayboot.desktop" > "$APPS_DIR/dayboot.desktop"

if [[ "$AUTOSTART" -eq 1 ]]; then
  mkdir -p "$AUTO_DIR"
  cp "$APPS_DIR/dayboot.desktop" "$AUTO_DIR/dayboot.desktop"
fi

echo "Installed DayBoot for Linux:"
echo "  CLI: $BIN_DIR/dayboot"
echo "  MCP: $BIN_DIR/dayboot-mcp"
echo "  Desktop launcher: $APPS_DIR/dayboot.desktop"
if [[ "$AUTOSTART" -eq 1 ]]; then
  echo "  Autostart: $AUTO_DIR/dayboot.desktop"
fi
