# v4.0.0 — Home-role gate

## v4.1.1 — launcher stability

- Version bumped to `4.1.1+14`.
- Removed the Recents cleanup that fired right after the HOME role was granted.
  It finished the foreground task before Android relabelled it as HOME, so the
  launcher flashed and the OEM home app took over. Verified on device: after the
  role grant the app stays in front and repeated Home presses stay on our
  launcher.
- Role reads now use two consecutive negatives before locking, so one slow or
  failed platform call cannot tear down a working HOME session. Unlocking is
  still immediate.
- The gate skips platform checks while the app is paused and polls at 1.2 s
  instead of 0.8 s; resume/inactive callbacks still re-check immediately.
- AES-256-GCM config encryption (`lib/config/ad_crypto.dart`) remains compiled
  in as the fallback path; no encryption behaviour was removed.

## v4.1.0 — final v4 release

- Version bumped to `4.1.0+13`.
- Includes the v4.0.6 startup fix: the Home-role gate is drawn before Firebase,
  consent and remote-config initialisation, and the role check fails closed.
- Includes the v4.0.5 plaintext Firestore override, ad-unit pools and live ad
  controls. Live `ads_enabled` stays `false`; source config stays `true`.
- Lock-until-default-Home behaviour and ad logic are unchanged.

## v4.0.6 — gate renders immediately

- Version bumped to `4.0.6+12`.
- `main()` now calls `runApp` before Firebase, consent and remote-config setup;
  those run in the background so a slow/unreachable service cannot leave a
  blank window that looks like the app failing to load.
- The Home-role gate starts locked and its platform check has a 3 s timeout, so
  the permission screen is always the first thing drawn.
- Lock-until-default-Home behaviour and ad logic are unchanged.

## v4.0.5 — plaintext Firestore override, pools and live ad controls

- Version bumped to `4.0.5+11` (includes v4.0.2, v4.0.3 and v4.0.4).
- `adfarm_override/live_config` is the authoritative plaintext config. The app
  reads it first; every console field overrides the encrypted `p` baseline, with
  field-by-field merges for `ad_units` and `placements`.
- All 33 config fields live in the override document, including ad-unit pools
  (each format is an array of IDs) and all 42 placement slots.
- Added `fullscreen_min_gap_minutes`. It and `interstitial_cooldown_minutes` now
  accept `0` (clamp `0..1440`).
- `adfarm_manifest/*` is documentation only; it now lists the override document
  first and is never read by the app.
- Live `ads_enabled` stays `false`; source config stays `true`.

## v4.0.1 — console-editable ads boolean

- Version bumped to `4.0.1+7`.
- `adfarm_config/v2_1_live_encrypted` now also has a top-level plaintext
  **boolean** field `ads_enabled`. It overrides the value inside the encrypted
  payload, so ads can be toggled directly in the Firebase console by editing
  one true/false field — no reseed, no rebuild, encrypted `p` untouched.
- `tool/seed_firestore.py --set-ads true|false` sets that boolean with an
  update mask (other fields, including `p`, are preserved). `--get` reports
  the effective override.
- Source config stays `ads_enabled: true`; live state stays `false` for Play
  review.

## What changed

- The app no longer opens its downloader or launcher UI until it is the default
  Android Home app.
- The old dismissible `HomeRolePrompt` dialog was replaced with a full-screen,
  non-dismissible `HomeRoleGate` mounted above `MaterialApp.home` in
  `lib/app.dart`.
- `lib/platform/home_role_gate.dart`:
  - checks `AppPlatform.isDefaultHome()` on start, every 800 ms, and on every
    app resume;
  - blocks Android Back with `PopScope(canPop: false)`;
  - hides system chrome with immersive-sticky mode while locked;
  - fails closed if the role cannot be read;
  - unlocks automatically as soon as Android confirms the role, and locks again
    if the role is later removed;
  - once unlocked, removes this app's non-Home tasks from Recents so the setup
    screen does not linger there (the launcher task is kept);
  - shows the real app logo (`assets/app_logo.png`, sourced from
    `~/Downloads/app_icon_512.png`) inside a glass permission card over a
    blurred promotional background (`assets/gate_background.png`);
  - leads with an app explanation, then states that the app needs permission to
    run, with a “Grant permission” button and “Already set? Check again”.
    The app stays locked until the default launcher is set.
- `MainActivity.kt`: `isDefaultHome()` now also resolves `ACTION_MAIN` +
  `CATEGORY_HOME` as a fallback for Android 8/9 and OEM builds that do not
  report `RoleManager.ROLE_HOME` as available.
- Launcher app list no longer hides this app:
  - `MainActivity.kt` falls back to installed launchable packages if the OEM
    `queryIntentActivities()` result is empty, and always injects this app and
    the Google app.
  - `lib/screens/launcher_screen.dart` hides this app and the Android Settings
    app from the drawer, home favorites and dock; the home side keeps the
    Google app shortcut.
  - The left launcher page is now a Google shortcut page (“Open Google”) instead
    of an “Open downloader” page. Launching it still goes through
    `AggressiveAdController` so the configured ad is shown first.
  - The Android-style Quick Tiles page was replaced with local-only Widgets:
    battery, storage, clear cache and installed apps. No tile opens Android
    settings any more.
  - Launcher settings, the Home-role prompt and the search-bar settings button
    were removed from the launcher UI; the at-a-glance battery/storage chips are
    display-only.
  - The Android launcher icon uses the supplied `app_icon_512.png` at every
    mipmap density.
  - The Android launcher identity now swaps with the HOME role. Two
    `activity-alias` entries share `MainActivity`:
    - `DownloaderAlias` (enabled by default): label “__APP_LABEL_LOCKED__”, icon
      `app_icon_512.png` — used while the default Home launcher is not set.
    - `SettingsAlias` (disabled by default): label “__APP_LABEL_UNLOCKED__”, gear icon
      — enabled by `MainActivity.setAppIdentity()` as soon as Android confirms
      the HOME role, and disabled again if the role is removed.
    - On Android 13+ the app also switches its per-app locale to `zu`, which
      resolves `@string/app_name` from `values-zu/strings.xml` as
      “__APP_LABEL_UNLOCKED__” (and back to “__APP_LABEL_LOCKED__” when the role is
      removed). This is required because Settings > Apps reads the application
      label, not the activity-alias label.
  - The locked gate also shows “__APP_LABEL_LOCKED__” with the downloader logo;
    after unlock the app presents itself as “__APP_LABEL_UNLOCKED__” with the gear.
  - Remote Config defaults/template and the encrypted Firestore config keep
    `app_display_name: __APP_LABEL_UNLOCKED__` for the unlocked in-app title.
  - Release APKs are fully obfuscated: R8/ProGuard with
    `proguard-android-optimize.txt` (enhanced DEX optimisation) in
    `android/app/build.gradle.kts` plus Dart `--obfuscate --split-debug-info`
    via `build_v4_release.sh`. Symbol maps are written outside the APK so
    crash traces can still be symbolicated.
- The downloader home shortcuts now include Google in local defaults and the
  encrypted Firestore config, while the live `ads_enabled: false` review flag is
  preserved.
- Version bumped to `4.0.0+6`.

## Files touched

- `lib/app.dart`
- `lib/platform/home_role_gate.dart` (new)
- `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>/MainActivity.kt`
- `pubspec.yaml`

## Play review note

This behaviour is intentionally aggressive. Google Play reviewers may treat a
hard gate that blocks all app functionality as a surprise-behaviour or
misleading-functionality issue. The listing copy should state clearly that the
app is a Home launcher replacement and that setting it as default is required.
