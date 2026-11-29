# Launcher architecture (AD_FARM v4.1.1)

All paths are relative to `AD_FARM_V4/` unless stated otherwise.

## 1. The runtime stack

### Flutter / Dart

| Path | Role |
| --- | --- |
| `lib/main.dart` | Calls `runApp()` first, then starts Firebase, consent and remote config in the background. This is what prevents a blank screen before the gate is drawn. |
| `lib/app.dart` | Mounts `HomeRoleGate` above `MaterialApp.home`; chooses `/launcher` route vs downloader shell. |
| `lib/platform/home_role_gate.dart` | Full-screen, non-dismissible gate. Starts locked, checks the HOME role, unlocks only when confirmed. Also drives the app-label/icon identity swap and system-UI mode. |
| `lib/platform/app_platform.dart` | Method-channel wrapper (`app.herohondas.baby/platform`) for role checks, identity swap, installed apps, battery/storage and app launch. |
| `lib/platform/home_role_prompt.dart` | Legacy dismissible prompt. Kept in source but not used by v4's hard gate. |
| `lib/screens/launcher_screen.dart` | The launcher itself: home screen, A–Z app drawer, quick tiles, widgets, pinned/dock storage, ad placements. |
| `lib/data/app_database.dart` | Local storage for pinned apps, dock, hidden packages and other launcher preferences. |
| `lib/config/remote_app_config.dart` | Firestore/Remote Config facade and console-override merge. |
| `lib/config/ad_crypto.dart` | AES-256-GCM fallback decryption. |
| `lib/ads/*` | Ad controllers, banners, native cards, app-open/interstitial managers, unit pools. |

### Android / Kotlin

| Path | Role |
| --- | --- |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Registers the method channel; enumerates installed apps with a 60 s cache; implements `isDefaultHome`, `requestDefaultHome`, `setAppIdentity`, `clearRecentTasks` (no-op), app launch and cache clearing. |
| `android/app/src/main/kotlin/.../LauncherActivity.kt` | The HOME activity. Extends `MainActivity` with launcher background mode. |
| `android/app/src/main/AndroidManifest.xml` | Declares `MainActivity`, `LauncherActivity` (HOME intent filter), `DownloaderAlias` and `SettingsAlias`, permissions and metadata. |
| `android/app/src/main/res/values/styles.xml` (or equivalent) | `LaunchTheme`, `NormalTheme`, `LauncherTheme`. |
| `android/app/src/main/res/mipmap*` | Downloader and settings icons. |

### Assets and config

| Path | Role |
| --- | --- |
| `assets/gate_background.png` | Background of the permission gate. |
| `assets/app_logo_downloader.png`, `assets/app_logo.png` | Identity assets. |
| `firebase.json`, `lib/firebase_options.dart`, `android/app/google-services.json` | Firebase wiring. Must be regenerated for a new Firebase project/package. |
| `firestore.rules` | Public read for the named collections, no client writes. |
| `firestore/ad_config_v2.json`, `firestore/ad_config_main.json` | Plaintext config seeds. |
| `tool/seed_firestore.py`, `tool/adfarm_crypto.py`, `tool/verify_v2_crypto.dart` | Firestore seeding and encryption tooling. |
| `remoteconfig.template.json` | Last-resort Remote Config defaults. |

## 2. The HOME-role flow

1. App starts. `runApp()` draws `VideoDownloaderApp` immediately.
2. `HomeRoleGate` starts with `_isDefault = false`, so the permission screen is
   the first frame.
3. A timer and lifecycle callbacks call `AppPlatform.isDefaultHome()`.
4. Kotlin checks `RoleManager.ROLE_HOME`, with a legacy HOME-intent resolve
   fallback.
5. On true: gate unlocks immediately, system UI is restored, and the identity
   swap enables `SettingsAlias` / disables `DownloaderAlias` (plus an Android 13+
   per-app locale change so Settings shows the new label).
6. On false: two consecutive negative readings are required before locking, so
   one slow platform call cannot tear down a working HOME session.
7. `clearRecentTasks` is intentionally a no-op. Finishing tasks after the role
   grant caused the launcher to flash and fall back to the OEM home app.

## 3. Identities

| State | App drawer icon/label | Gate |
| --- | --- | --- |
| HOME role not held | `Video Downloader`, downloader icon | Locked, non-dismissible |
| HOME role held | `System Settings`, gear icon | Unlocked, launcher usable |

The identity swap is cosmetic relative to the gate: if the native swap fails,
the gate still obeys the real role state.

## 4. Things that must be changed in any derived app

- Package ID / applicationId.
- Kotlin namespace and Java/Kotlin package declarations.
- Method channel string in `lib/platform/app_platform.dart` and `MainActivity.kt`.
- Alias component names in `MainActivity.kt` and `AndroidManifest.xml`.
- `OWN_PACKAGE` in `MainActivity.kt`.
- App name, icons, gate background, theme.
- Firebase options and `google-services.json`.
- AdMob app ID and ad unit IDs.
- Firestore project/database and encryption key material.
- Play listing, privacy policy and support contact.

## 5. What should NOT be changed casually

- `runApp()` before service initialisation.
- Gate starts locked.
- Two-negative hysteresis before locking.
- `clearRecentTasks()` no-op.
- Public-read Firestore rules with no client writes.
- Deep merge of `ad_units` and `placements` when console fields override the
  encrypted baseline.
