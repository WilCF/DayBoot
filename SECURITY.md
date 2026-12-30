# Security Policy

DayBoot is **100% local-first** with zero backend servers, zero user accounts, zero analytics, and zero runtime JavaScript dependencies.

## Security Boundaries
- **macOS (`apps/macos/`):** Reads/writes local JSON at `~/Library/Application Support/DayBoot/state.json`, generates local `.ics` calendar files on user request, and never opens network sockets.
- **Mobile/Web (`apps/mobile/`):** Persists data in browser `localStorage`, validates imported JSON backups before modifying state, and escapes/renders all user text safely without raw HTML injection.
- **Emergency Unlock:** macOS kiosk locking intentionally includes both triple-click lock icon and `Cmd+Shift+Option+E` so no user is trapped during a real emergency.

## Reporting a Vulnerability
If you find a security issue (e.g., XSS in the PWA, unsafe JSON import, path issue in scripts, or macOS privilege/lockout bug), please use **GitHub Private Vulnerability Reporting** or open a minimal issue without exposing private data. Do not paste secrets or personal task data in public reports.
