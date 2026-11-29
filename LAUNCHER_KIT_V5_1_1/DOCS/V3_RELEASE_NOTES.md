# AD_FARM v3.0.0 — launcher UI refresh

v3 keeps the v2.1.1 encrypted Firestore and ad-pool behaviour, and adds a
cleaner launcher experience.

## UI changes

- App drawer is a real alphabetical grid with section headers, app counts, and
  a right-side A–Z fast-scroll rail with drag bubble.
- Quick Tiles use Android-style two-column rounded cards grouped into Network,
  Sound & screen, and Device & system. Tiles open the matching Android panel.
- Added Internet, Wi‑Fi, Bluetooth, Airplane mode, data usage, hotspot,
  NFC, Cast, volume, display, wallpaper, notifications, DND, battery, storage,
  apps, location, security, accounts, date/time, accessibility, language,
  keyboard, printing, and developer options.
- Home has a small at-a-glance widget for battery, free storage, and app count.
- Launcher background is a readable gradient when not running as Android Home.
- Version: `3.0.0+5`

## Verification

- `flutter analyze`: 0 errors; existing info-level lints only.
- Release APK built and installed on `RZGL416WMQT` (SM-S948B).
- Firebase source still resolves to `adfarm_config/v2_1_live_encrypted`.
- Battery and storage values load on-device without crashing.

APK: `app-release-v3.0.0.apk`
SHA-256: `03eab3f9d53112d1eda2873dc48eea84e89f823fa14c889f777c66c92416dab4`
