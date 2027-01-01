# Running DayBoot on macOS, Windows, Linux, Raspberry Pi & Mixed Setups

Every DayBoot surface shares the exact same **`schemas/dayboot-state.v1.schema.json`**, **`schemas/dayboot-inbox.v1.schema.json`**, **`design/tokens.json`**, and **zero-dependency `packages/dayboot-mcp/`** runtime — so you can run a single machine or **any mix** of Mac, Windows, Linux, Raspberry Pi, iPhone, and Android.

## Platform Matrix

| Platform | Best Mode | Data Directory | Auto-Start / Kiosk |
| --- | --- | --- | --- |
| **macOS 14+** | Native SwiftUI/AppKit app (`apps/macos/`) | `~/Library/Application Support/DayBoot` | LaunchAgent + multi-display blocker (`⌘⇧⌥E` escape) |
| **Windows 10/11** | Edge/Chrome App or Kiosk Mode + `dayboot serve` (`apps/windows/`) | `%APPDATA%\DayBoot` | `install-startup.ps1` (Scheduled Task at logon) |
| **Linux (X11/Wayland)** | Chromium/Chrome App or Kiosk + `dayboot serve` (`apps/linux/`) | `~/.local/share/dayboot` (or `$XDG_DATA_HOME/dayboot`) | `install-linux.sh` (XDG `.desktop` + autostart) |
| **Raspberry Pi** (Zero 2 W / 3 / 4 / 5) | Always-on LAN/Tailscale Hub (`dayboot-hub.service`) + optional Desk Kiosk (`apps/pi/`) | `~/.local/share/dayboot` | `install-pi.sh` (`--kiosk` optional) |
| **iPhone / iPad** | Installable offline PWA (`apps/mobile/`) | Browser `localStorage` (or synced to Hub) | Safari → Add to Home Screen + Shortcuts + Guided Access |
| **Android** | Installable offline PWA (`apps/mobile/`) | Browser `localStorage` (or synced to Hub) | Chrome → Install app + Share Target + Routines |

---

## Quick Setup by Platform

### Windows 10/11 (PowerShell)
Requires Node.js 20+.
```powershell
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

# Launch immediately in Edge/Chrome app mode
powershell -ExecutionPolicy Bypass -File .\apps\windows\start-dayboot.ps1

# Optional fullscreen kiosk mode on logon
powershell -ExecutionPolicy Bypass -File .\apps\windows\install-startup.ps1 -Kiosk

# Or point this PC at a Raspberry Pi / Linux / Mac Hub instead:
powershell -ExecutionPolicy Bypass -File .\apps\windows\install-startup.ps1 -HubUrl http://dayboot.local:41777
```

### Linux Desktop (Ubuntu, Fedora, Arch, etc.)
Requires Node.js 20+.
```bash
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

# Installs CLI/MCP shims (~/.local/bin), app launcher & autostart
./apps/linux/install-linux.sh

# Optional kiosk mode or remote Pi/LAN Hub:
./apps/linux/install-linux.sh --kiosk --hub http://dayboot.local:41777
```

### Raspberry Pi (Always-On Hub and/or Desk Terminal)
Requires Node.js 20+ (runs comfortably in ~25 MB RAM on Pi Zero 2 W, Pi 3, Pi 4, or Pi 5).
```bash
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

# Headless Hub (generates a chmod 600 Bearer token in ~/.config/dayboot/hub.env)
./apps/pi/install-pi.sh

# Dedicated desk touchscreen kiosk + Hub:
./apps/pi/install-pi.sh --kiosk
```
Read your token locally on the Pi:
```bash
grep DAYBOOT_TOKEN ~/.config/dayboot/hub.env
```

---

## Mixing Multiple Devices (Pick Your Topology)

### 1. Raspberry Pi / Linux Hub + Any Mix of Mac, Windows, Linux, iPhone & Android
1. Run `./apps/pi/install-pi.sh` on your Pi (or `node packages/dayboot-mcp/src/cli.mjs serve --host 0.0.0.0 --token <SECRET>` on a home Linux/Windows/Mac box — we strongly recommend **Tailscale** or LAN-only firewalling rather than exposing port `41777` to the open internet!).
2. On every phone/browser/desktop: open **DayBoot → Settings → DayBoot Hub Sync**, enter the Hub URL (e.g. `http://dayboot.local:41777` or your Tailscale MagicDNS URL) + Bearer token, and click **Test Hub → Pull / Push**.
3. Agents on **any** machine can push directly to the Hub:
   ```bash
   curl -X POST http://dayboot.local:41777/api/inbox \
     -H "Authorization: Bearer $DAYBOOT_TOKEN" \
     -H "Content-Type: application/json" \
     -d '{"op":"propose_task","title":"Review PR #42","provider":"github"}'
   ```

### 2. Zero-Hub Folder Sync (Syncthing / iCloud Drive / Dropbox / Google Drive)
1. Point DayBoot (Mac, or `settings.syncFolderPath` on Windows/Linux/Pi) at a shared folder.
2. DayBoot atomically mirrors **`TODAY.md`**, **`today.json`**, and reads **`inbox/`** on every save.
3. Run `dayboot sync` via cron/Task Scheduler on headless machines to ingest `inbox/` and refresh `TODAY.md`.

### 3. Manual Cross-Device Backup (Zero Setup)
Export **`dayboot-state.json`** from **Settings → Export Backup** on one OS and import it on any other OS (strictly validated against `schemas/dayboot-state.v1.schema.json`).

---

## Security Notes for `dayboot serve` (Hub Mode)
- Defaults to **`127.0.0.1`** (loopback-only).
- **Fails closed:** refuses to bind to `0.0.0.0` or any non-loopback address unless **`--token` / `DAYBOOT_TOKEN`** is configured (checked with constant-time `crypto.timingSafeEqual`).
- Static file serving strictly rejects path traversal (`403 Forbidden`).
- Private reflections (`mantra`, `selfCare`, `bodyNeeds`, shutdown win) are omitted from `TODAY.md` / `today.json` unless `exportPrivateReflections` is explicitly enabled.
