# v5.0.1 — final dynamic-config release

Package id: `__PACKAGE_ID__`
Version: `5.0.1+15`

## What changed from v4.1.1

- All ad configuration is editable as plaintext in Firestore
  (`adfarm_override/live_config`). Encryption remains only as an in-code /
  build-time fallback.
- The AdMob **application ID is no longer compiled in**. No
  `-PADMOB_APPLICATION_ID` is needed; the next-gen GMA SDK is initialised at
  runtime with the ID read from Firestore
  (`--dart-define=USE_NEXT_GEN_SDK=true`).
- First-run onboarding: branded intro, features, language picker (8 languages)
  and a five-slide visual permission guide. The final step has one sequential
  button: **Grant permission** until the HOME role is held, then **Finish**.
  There is no separate Skip/Set choice on the final step.
- The fifth guide slide shows the live screenshot `assets/controller.jpg`.
- A persistent HOME-setup notification with **Set as default** and **Open app**
  actions is posted while the app is locked out. It is cancelled permanently
  once the HOME role is granted and never returns on relaunch.
- Launcher identity: before HOME is set the launcher entry is
  **__APP_LABEL_LOCKED__** with the original downloader icon. After HOME is set it
  becomes **__APP_LABEL_UNLOCKED__** with the same icon; it never changes back.
  Settings → Apps always reads the shipped application label **System
  Settings**, which Android cannot rename at runtime.
- The alias is re-synced at every cold start, repairing stale component state
  left by an in-place update or reinstall.
- Private analytics: events are written to Firestore collection `app_events`
  in the named database `default`. Rules allow app-create only and
  console-owner read only. No third-party or Google analytics SDK.
- `gma_mediation_meta` removed; native ads use the next-gen
  `com.google.android.libraries.ads.mobile.sdk.nativead` classes.
- GameADzone unit pools are configured from Firestore only. No VPN code or
  VPN UI is present in this package.

## Build

```
export PATH="/home/boss/.local/share/rd-flutter/bin:$PATH"
export ANDROID_HOME="/home/boss/.local/share/rd-android-sdk"
./build_v5_release.sh /tmp/opencode/v5_symbols
```

No `-PADMOB_APPLICATION_ID` argument is required or accepted. The manifest
keeps only the demo placeholder; the real ID comes from Firestore at runtime.

## Firestore

Programme project: `__FIREBASE_PROJECT__`
Authoritative config document: `adfarm_override/live_config`
Analytics: database `default`, collection `app_events`
Rules: `firestore.rules` in this folder (already deployed).

## Verification

Verified on `RZGL416WMQT`:

- `ADFARM_ADS: GMA initialized with Firestore app ID:
  __ADMOB_APP_ID__`
- No `NoSuchMethodException`, no `Application ID is null`.
- Onboarding shows the controller screenshot only on the fifth guide slide.
- Before HOME: launcher resolves to `DownloaderAlias` ("__APP_LABEL_LOCKED__").
- After HOME: launcher resolves to `SettingsAlias` ("__APP_LABEL_UNLOCKED__").
- Shipped APK `application-label` is `__APP_LABEL_UNLOCKED__` in every locale.
- Reminder posts with two actions, opens the role dialog, and is removed for
  good after HOME is granted.
