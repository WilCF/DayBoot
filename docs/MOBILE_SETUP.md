# Mobile Setup Guide (iPhone & Android)

DayBoot's cross-platform PWA (`apps/mobile/`) gives you the full morning planning ritual, `meditate` daily habit, Side-Quest Parking Lot, Focus/Warm-Up timers, Evening Shutdown, and clean-room coaching cards right on your phone — **offline-first, free, zero tracking, zero app store account required**.

Because mobile operating systems intentionally prevent web apps from forcibly locking your entire phone, below is the exact **zero-cost setup** that turns DayBoot into your morning first-interaction gate on iPhone and Android today.

---

## iPhone / iPad (iOS 16+)

### Step 1 — Install DayBoot to your Home Screen
1. Open the hosted DayBoot URL (GitHub Pages: `https://wilcf.github.io/DayBoot/`) in **Safari**.
2. Tap the **Share** button → **Add to Home Screen** → **Add**.
3. Open **DayBoot** from your Home Screen (runs full-screen, offline-capable, separate from browser tabs).

### Step 2 — Auto-open DayBoot every morning (Shortcuts Automation)
1. Open Apple **Shortcuts** → **Automation** tab → **+**.
2. Choose **Time of Day** (e.g., 7:00 AM) *or* **Sleep** → **When Waking Up** (*or* "When Turning Off Sleep Focus").
3. Select **Run Immediately** (disable "Notify When Run" if preferred).
4. Add action: **Open App** → choose **DayBoot** (or **Open URL** → your DayBoot URL).

### Step 3 — Optional strict modal lock (Guided Access)
- In **Settings → Accessibility → Guided Access**, turn **Guided Access** ON and set a passcode (or Face ID).
- While DayBoot is open, **triple-click the side button** to pin DayBoot to the screen until you finish planning, then triple-click again to unlock.

---

## Android (Chrome / Edge / Firefox)

### Step 1 — Install DayBoot as an app
1. Open `https://wilcf.github.io/DayBoot/` in **Chrome** (or Edge).
2. Tap the **⋮ menu** → **Install app** (or **Add to Home screen**).
3. Launch DayBoot from your app drawer.

### Step 2 — Auto-open every morning (Modes & Routines / Tasker)
- **Samsung Galaxy (Modes & Routines):** Settings → Modes and Routines → Routines → `+` → If: *Sleep Mode ends* (or *First unlock after 6:00 AM*) → Then: *Open an app → DayBoot*.
- **Pixel / other Android:** Use **Digital Wellbeing → Bedtime Mode** or **MacroDroid / Tasker** (*Display Unlocked* first time after 4:00 AM → *Launch DayBoot*).

### Step 3 — Optional strict lock (App Pinning)
- Settings → Security & privacy → More security settings → **App pinning** → ON.
- Open DayBoot → swipe up to Recents → tap the DayBoot icon → **Pin**. Unpin once *"Now Go Own Your Day."* turns green.

---

## Syncing / Backing Up Between Mac and Phone

DayBoot never uploads your data to any server. Both **DayBoot macOS** and **DayBoot Mobile/Web** read and write the same **`schemas/dayboot-state.v1.schema.json`** format:
- Export `dayboot-state.json` from **Settings → Export Backup** on one device.
- Transfer via AirDrop, iCloud Drive, LocalSend, Syncthing, or email-to-self.
- Import on the other device via **Settings → Import Backup** (strictly validated before overwriting).

---

## Native OS-Lock Roadmap (For Contributors)

Community PRs adding optional native mobile wrappers are warmly welcome! Here are the platform realities:
- **iOS Native (`FamilyControls` + `ManagedSettings` + `DeviceActivity`):** True OS-level app shielding on iOS requires a paid Apple Developer Program membership and Apple's special Family Controls distribution entitlement.
- **Android Native (Kotlin + `SYSTEM_ALERT_WINDOW` / `UsageStatsManager` / `BOOT_COMPLETED`):** Can intercept screen unlock or app launches locally without Play Store billing, distributable as an F-Droid / sideloaded APK.
