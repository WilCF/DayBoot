#!/usr/bin/env bash
set -euo pipefail
rm -f "$HOME/.local/bin/dayboot" "$HOME/.local/bin/dayboot-mcp" \
      "$HOME/.local/share/applications/dayboot.desktop" \
      "$HOME/.config/autostart/dayboot.desktop"
echo "Removed DayBoot Linux launchers and CLI shims."
