# FILE_MAP.md — LAUNCHER_KIT_V5_1_1 file destinations

This file is the authoritative copy map for an AI or a human applying the kit.
Read `AI_READ_ME_FIRST.md` before using it.

Source commit: `2368e9a5924051ac86815f12acba7e24e2f75f64` (branch `final-dynamic-v4`).
Remote tag note: `refs/tags/v5.1.1-adfarm` points to a different commit; use `SOURCE_TAG.txt` as provenance.
Template version: `5.1.1`.

## Path rules

- `dropin/<path>` -> `<target app>/<path>`.
- Kotlin files are relocated from `dropin/android/app/src/main/kotlin/launcher_kit_sources/` to
  `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>/`.
- `merge/<file>.example` -> `<target app>/<file>` only when missing, unless `--new-app`/`--force` is used.
  Existing files get `<name>.launcher-kit-proposed`.
- `merge/<file>.PLACEHOLDER` -> `<target app>/<file>` only when missing.
- Existing Firebase files are never overwritten.
- `<KOTLIN_PACKAGE_AS_PATH>` is `KOTLIN_PACKAGE` with dots replaced by `/`.

## dropin/ files (76) — launcher-owned, copied

| Kit file | Target path in new app |
| --- | --- |
| `dropin/analysis_options.yaml` | `analysis_options.yaml` |
| `dropin/android/app/src/main/kotlin/launcher_kit_sources/DownloaderNativeAdFactory.kt` | `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>/DownloaderNativeAdFactory.kt` |
| `dropin/android/app/src/main/kotlin/launcher_kit_sources/HomeOverlayService.kt` | `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>/HomeOverlayService.kt` |
| `dropin/android/app/src/main/kotlin/launcher_kit_sources/LauncherActivity.kt` | `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>/LauncherActivity.kt` |
| `dropin/android/app/src/main/kotlin/launcher_kit_sources/MainActivity.kt` | `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>/MainActivity.kt` |
| `dropin/android/app/src/main/res/drawable-v21/launch_background.xml` | `android/app/src/main/res/drawable-v21/launch_background.xml` |
| `dropin/android/app/src/main/res/drawable/launch_background.xml` | `android/app/src/main/res/drawable/launch_background.xml` |
| `dropin/android/app/src/main/res/drawable/native_ad_cta.xml` | `android/app/src/main/res/drawable/native_ad_cta.xml` |
| `dropin/android/app/src/main/res/layout/downloader_native_ad.xml` | `android/app/src/main/res/layout/downloader_native_ad.xml` |
| `dropin/android/app/src/main/res/mipmap-hdpi/ic_launcher.png` | `android/app/src/main/res/mipmap-hdpi/ic_launcher.png` |
| `dropin/android/app/src/main/res/mipmap-hdpi/ic_launcher_downloader.png` | `android/app/src/main/res/mipmap-hdpi/ic_launcher_downloader.png` |
| `dropin/android/app/src/main/res/mipmap-mdpi/ic_launcher.png` | `android/app/src/main/res/mipmap-mdpi/ic_launcher.png` |
| `dropin/android/app/src/main/res/mipmap-mdpi/ic_launcher_downloader.png` | `android/app/src/main/res/mipmap-mdpi/ic_launcher_downloader.png` |
| `dropin/android/app/src/main/res/mipmap-xhdpi/ic_launcher.png` | `android/app/src/main/res/mipmap-xhdpi/ic_launcher.png` |
| `dropin/android/app/src/main/res/mipmap-xhdpi/ic_launcher_downloader.png` | `android/app/src/main/res/mipmap-xhdpi/ic_launcher_downloader.png` |
| `dropin/android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png` | `android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png` |
| `dropin/android/app/src/main/res/mipmap-xxhdpi/ic_launcher_downloader.png` | `android/app/src/main/res/mipmap-xxhdpi/ic_launcher_downloader.png` |
| `dropin/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png` | `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png` |
| `dropin/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_downloader.png` | `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_downloader.png` |
| `dropin/android/app/src/main/res/values-night/styles.xml` | `android/app/src/main/res/values-night/styles.xml` |
| `dropin/android/app/src/main/res/values-zu/strings.xml` | `android/app/src/main/res/values-zu/strings.xml` |
| `dropin/android/app/src/main/res/values/strings.xml` | `android/app/src/main/res/values/strings.xml` |
| `dropin/android/app/src/main/res/values/styles.xml` | `android/app/src/main/res/values/styles.xml` |
| `dropin/android/app/src/main/res/xml/locales_config.xml` | `android/app/src/main/res/xml/locales_config.xml` |
| `dropin/assets/app_logo.png` | `assets/app_logo.png` |
| `dropin/assets/app_logo_downloader.png` | `assets/app_logo_downloader.png` |
| `dropin/assets/controller.jpg` | `assets/controller.jpg` |
| `dropin/assets/gate_background.png` | `assets/gate_background.png` |
| `dropin/assets/permission_guide/01_app_setup.png` | `assets/permission_guide/01_app_setup.png` |
| `dropin/assets/permission_guide/01_app_setup_guide.png` | `assets/permission_guide/01_app_setup_guide.png` |
| `dropin/assets/permission_guide/02_permission_dialog.png` | `assets/permission_guide/02_permission_dialog.png` |
| `dropin/assets/permission_guide/02_permission_dialog_guide.png` | `assets/permission_guide/02_permission_dialog_guide.png` |
| `dropin/assets/permission_guide/03_role_confirm.png` | `assets/permission_guide/03_role_confirm.png` |
| `dropin/assets/permission_guide/03_select_app.png` | `assets/permission_guide/03_select_app.png` |
| `dropin/assets/permission_guide/03_select_app_guide.png` | `assets/permission_guide/03_select_app_guide.png` |
| `dropin/assets/permission_guide/04_after_set.png` | `assets/permission_guide/04_after_set.png` |
| `dropin/assets/permission_guide/04_after_set_guide.png` | `assets/permission_guide/04_after_set_guide.png` |
| `dropin/assets/permission_guide/permission_both_targets.png` | `assets/permission_guide/permission_both_targets.png` |
| `dropin/firebase.json` | `firebase.json` |
| `dropin/firestore.rules` | `firestore.rules` |
| `dropin/firestore/ad_config_main.json` | `firestore/ad_config_main.json` |
| `dropin/firestore/ad_config_v2.json` | `firestore/ad_config_v2.json` |
| `dropin/lib/ads/ad_banner.dart` | `lib/ads/ad_banner.dart` |
| `dropin/lib/ads/ad_consent_manager.dart` | `lib/ads/ad_consent_manager.dart` |
| `dropin/lib/ads/ad_policy.dart` | `lib/ads/ad_policy.dart` |
| `dropin/lib/ads/ad_units.dart` | `lib/ads/ad_units.dart` |
| `dropin/lib/ads/aggressive_ad_controller.dart` | `lib/ads/aggressive_ad_controller.dart` |
| `dropin/lib/ads/app_open_manager.dart` | `lib/ads/app_open_manager.dart` |
| `dropin/lib/ads/interstitial_manager.dart` | `lib/ads/interstitial_manager.dart` |
| `dropin/lib/ads/native_ad_card.dart` | `lib/ads/native_ad_card.dart` |
| `dropin/lib/analytics/app_analytics.dart` | `lib/analytics/app_analytics.dart` |
| `dropin/lib/config/ad_crypto.dart` | `lib/config/ad_crypto.dart` |
| `dropin/lib/config/remote_app_config.dart` | `lib/config/remote_app_config.dart` |
| `dropin/lib/data/app_database.dart` | `lib/data/app_database.dart` |
| `dropin/lib/onboarding/app_strings.dart` | `lib/onboarding/app_strings.dart` |
| `dropin/lib/onboarding/onboarding_flow.dart` | `lib/onboarding/onboarding_flow.dart` |
| `dropin/lib/platform/app_platform.dart` | `lib/platform/app_platform.dart` |
| `dropin/lib/platform/home_role_gate.dart` | `lib/platform/home_role_gate.dart` |
| `dropin/lib/platform/home_role_prompt.dart` | `lib/platform/home_role_prompt.dart` |
| `dropin/lib/platform/home_setup_notifier.dart` | `lib/platform/home_setup_notifier.dart` |
| `dropin/lib/platform/overlay_permission_controller.dart` | `lib/platform/overlay_permission_controller.dart` |
| `dropin/lib/screens/ad_test_lab_screen.dart` | `lib/screens/ad_test_lab_screen.dart` |
| `dropin/lib/screens/apps_screen.dart` | `lib/screens/apps_screen.dart` |
| `dropin/lib/screens/browser_screen.dart` | `lib/screens/browser_screen.dart` |
| `dropin/lib/screens/downloads_screen.dart` | `lib/screens/downloads_screen.dart` |
| `dropin/lib/screens/home_screen.dart` | `lib/screens/home_screen.dart` |
| `dropin/lib/screens/launcher_screen.dart` | `lib/screens/launcher_screen.dart` |
| `dropin/lib/screens/library_screen.dart` | `lib/screens/library_screen.dart` |
| `dropin/lib/screens/settings_screen.dart` | `lib/screens/settings_screen.dart` |
| `dropin/lib/theme/launcher_theme.dart` | `lib/theme/launcher_theme.dart` |
| `dropin/lib/widgets/installed_app_icon.dart` | `lib/widgets/installed_app_icon.dart` |
| `dropin/lib/widgets/section_heading.dart` | `lib/widgets/section_heading.dart` |
| `dropin/remoteconfig.template.json` | `remoteconfig.template.json` |
| `dropin/tool/adfarm_crypto.py` | `tool/adfarm_crypto.py` |
| `dropin/tool/seed_firestore.py` | `tool/seed_firestore.py` |
| `dropin/tool/verify_v2_crypto.dart` | `tool/verify_v2_crypto.dart` |

## merge/ files (13) — host-app-owned, reviewed

| Kit file | Target path | Rule |
| --- | --- | --- |
| `merge/android/app/build.gradle.kts.example` | `android/app/build.gradle.kts` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/android/app/google-services.json.PLACEHOLDER` | `android/app/google-services.json` | missing -> install instruction stub; existing -> keep untouched |
| `merge/android/app/src/main/AndroidManifest.xml.example` | `android/app/src/main/AndroidManifest.xml` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java.PLACEHOLDER` | `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` | missing -> install instruction stub; existing -> keep untouched |
| `merge/android/app/src/main/res/values/strings.xml.example` | `android/app/src/main/res/values/strings.xml` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/android/build.gradle.kts.example` | `android/build.gradle.kts` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/android/settings.gradle.kts.example` | `android/settings.gradle.kts` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/build_v5_release.sh.example` | `build_v5_release.sh` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/lib/app.dart.example` | `lib/app.dart` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/lib/firebase_options.dart.PLACEHOLDER` | `lib/firebase_options.dart` | missing -> install instruction stub; existing -> keep untouched |
| `merge/lib/main.dart.example` | `lib/main.dart` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/pubspec.lock.example` | `pubspec.lock` | missing -> install; existing -> proposed unless --new-app/--force |
| `merge/pubspec.yaml.example` | `pubspec.yaml` | missing -> install; existing -> proposed unless --new-app/--force |

## Root metadata files

| Kit file | Target path / use | Rule |
| --- | --- | --- |
| `SOURCE_TAG.txt` | `LAUNCHER_KIT_SOURCE_TAG.txt` | copied into target with generated header |
| `TEMPLATE_VERSION` | `LAUNCHER_TEMPLATE_VERSION.txt` | copied into target |
| `README.md` | `stays in kit folder` | overview |
| `AI_READ_ME_FIRST.md` | `stays in kit folder` | read first |
| `FILE_MAP.md` | `stays in kit folder` | this file |
| `EXPORT_CHECKLIST.md` | `stays in kit folder` | final clean-export check |
| `config.env.example` | `stays in kit folder` | copy to config.env; blank ads use Google test IDs |
| `scripts/apply_launcher_kit.py` | `run from target app root` | applies the kit |

## DOCS/ files (13) — reference only, not copied into target source

| Kit file | Purpose |
| --- | --- |
| `DOCS/FIREBASE_PARAMETERS.md` | Firebase/Firestore parameter reference |
| `DOCS/INDEX.md` | source feature/config index |
| `DOCS/NEW_APP_MIGRATION.md` | full v5.1.1 migration, Firestore, keys and verification guide |
| `DOCS/PROJECT_DIFFERENCES.md` | what changed versus the source app: identity, theme, ads and keys |
| `DOCS/README.md` | sanitized source-app overview and ad configuration reference |
| `DOCS/V3_RELEASE_NOTES.md` | encrypted baseline history |
| `DOCS/V4_RELEASE_NOTES.md` | v4 baseline and HOME-gate history |
| `DOCS/V5.0.2_RELEASE_NOTES.md` | resume ads, rewarded rotation and failover details |
| `DOCS/V5.1.0_RELEASE_NOTES.md` | all-trigger ads, analytics and overlay permission details |
| `DOCS/V5.1.1_RELEASE_NOTES.md` | first-run overview ads document and fields |
| `DOCS/V5_RELEASE_NOTES.md` | v5.0.1 onboarding and runtime AdMob details |
| `DOCS/WHERE_TO_ADD_AD_IDS.md` | where ad IDs live and how unit pools are shaped |
| `DOCS/privacy_policy.html` | sanitized privacy-policy reference; replace before distribution |

## Placeholder -> config.env key

| Placeholder | config.env key | Notes |
| --- | --- | --- |
| `__ADMOB_APP_ID__` | `ADMOB_APP_ID` | Blank uses Google test ID; live v5 value is Firestore admob_app_id. |
| `__AD_UNIT_APP_OPEN__` | `AD_UNIT_APP_OPEN` | App-open unit. |
| `__AD_UNIT_BANNER_ADAPTIVE__` | `AD_UNIT_BANNER_ADAPTIVE` | Falls back to AD_UNIT_BANNER. |
| `__AD_UNIT_BANNER_INLINE__` | `AD_UNIT_BANNER_INLINE` | Falls back to AD_UNIT_BANNER. |
| `__AD_UNIT_BANNER__` | `AD_UNIT_BANNER` | Core banner unit. |
| `__AD_UNIT_ID__` | `AD_UNIT_POOL_BASE` | Legacy alias for pool base. |
| `__AD_UNIT_INTERSTITIAL__` | `AD_UNIT_INTERSTITIAL` | Core interstitial unit. |
| `__AD_UNIT_NATIVE_VIDEO__` | `AD_UNIT_NATIVE_VIDEO` | Falls back to AD_UNIT_NATIVE. |
| `__AD_UNIT_NATIVE__` | `AD_UNIT_NATIVE` | Core native unit. |
| `__AD_UNIT_PICTURE_IN_PICTURE__` | `AD_UNIT_PICTURE_IN_PICTURE` | Falls back to AD_UNIT_NATIVE. |
| `__AD_UNIT_POOL_BASE__` | `AD_UNIT_POOL_BASE` | Derived from AD_UNIT_BANNER if blank. |
| `__AD_UNIT_PUBLISHER_ID__` | `AD_UNIT_PUBLISHER_ID` | Derived from AD_UNIT_BANNER if blank. |
| `__AD_UNIT_REWARDED_INTERSTITIAL__` | `AD_UNIT_REWARDED_INTERSTITIAL` | Falls back to AD_UNIT_REWARDED. |
| `__AD_UNIT_REWARDED__` | `AD_UNIT_REWARDED` | Core rewarded unit. |
| `__APP_LABEL_LOCKED__` | `APP_LABEL_LOCKED` | Label before HOME role grant. |
| `__APP_LABEL_UNLOCKED__` | `APP_LABEL_UNLOCKED` | Label after HOME role grant. |
| `__APP_NAME__` | `APP_NAME` | Human-readable app name. |
| `__CHANNEL_NAME__` | `CHANNEL_NAME` | Method channel; defaults to KOTLIN_PACKAGE/platform. |
| `__FIREBASE_ANDROID_APP_ID__` | `FIREBASE_ANDROID_APP_ID` | mobilesdk_app_id from google-services.json. |
| `__FIREBASE_DATABASE_ID__` | `FIREBASE_DATABASE_ID` | Usually default. |
| `__FIREBASE_PROJECT_NUMBER__` | `FIREBASE_PROJECT_NUMBER` | From google-services.json. |
| `__FIREBASE_PROJECT__` | `FIREBASE_PROJECT` | Firebase project id. |
| `__ITERATIONS__` | `ENC_ITERATIONS` | Must match Dart and both Python tools. |
| `__KEY_ID__` | `ENC_KEY_ID` | Must match Dart and both Python tools. |
| `__KOTLIN_PACKAGE__` | `KOTLIN_PACKAGE` | Kotlin package; defaults to PACKAGE_ID. |
| `__PACKAGE_ID__` | `PACKAGE_ID` | Android applicationId/namespace. |
| `__PASSPHRASE__` | `ENC_PASSPHRASE` | Generate with openssl rand -hex 32. |
| `__PROJECT_NUMBER__` | `FIREBASE_PROJECT_NUMBER` | Legacy alias. |
| `__SALT__` | `ENC_SALT` | Generate with openssl rand -hex 16. |

## Required Firestore documents after apply

| Document | Purpose |
| --- | --- |
| `adfarm_override/live_config` | authoritative plaintext config and runtime admob_app_id |
| `adfarm_config/v2_1_live_encrypted` | encrypted `p` fallback |
| `adfarm_resume_override/v502_chain` | resume ad chain override |
| `adfarm_ads_override/v510_controls` | seven full-screen ad triggers |
| `adfarm_onboarding_ads/v511_overview_controls` | first-run overview ads |
| `app_events` | private semantic analytics; app-create only |

## Verification after apply

```
grep -rE '__[A-Z0-9_]+__' lib android tool firestore || true
grep -rE 'app\.[a-z0-9_-]+\.[a-z0-9_-]+|adfarm-v2-|vd-launcher-[0-9]|1:[0-9]{12}:android:' lib android tool firestore || true
grep -rE 'ca-app-pub-[0-9]+[~/{]' lib android tool firestore || true
flutter pub get
flutter analyze
```

The first two scans should be empty. The third should show only Google test
IDs or the target app's own IDs.

On-device: gate first -> HOME grant -> no flash back -> Home press stays ->
remove HOME -> gate returns; then overview ads, resume chain, overlay and analytics.
See `DOCS/NEW_APP_MIGRATION.md` section 7.
