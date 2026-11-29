# INDEX — AD_FARM V3.0

Quick index of every folder and file in `AD_FARM_V2/`. Use it to find where a
control lives before opening anything else. Last updated 2026-11-14, together
with change set `changes/2026-11-14-v2.1-pools-named-firestore/` and the
v3.0.0 follow-up in `changes/2026-11-14-v3.0.0-no-cooldown/`.

**One-line orientation:** private full-clone launcher kit of the Video
Downloader & Home launcher whose every ad setting (formats, units, pools,
placements, positions, full-screen failover chains) is controlled live from an
AES-256-GCM-encrypted Firestore document, with a plaintext fallback and Remote
Config as the last resort. Policy-violating by design — keep private.

**Published at:** `https://github.com/DHRUV-MULANI/the_destiniy_adfarm`
(private repo).

| Release | Build | APK asset |
| --- | --- | --- |
| `v1.0.0-adfarm` | `AD_FARM/` · `1.0.0+1` | `app-release.apk` + original 3.0.0 bundles |
| `v2.0.0-adfarm` | `AD_FARM_V2/` · `2.0.0+2` | `app-release-v2.0.0.apk` |
| `v2.1.0-adfarm` | `AD_FARM_V2/` · `2.1.0+3` | `app-release-v2.1.0.apk` |
| `v3.0.0-adfarm` (latest) | `AD_FARM_V2/` · `3.0.0+5` | `app-release-v3.0.0.apk` |

`AD_FARM/` stays the v1 line and is not modified by v2 work.

| `V3_RELEASE_NOTES.md` | v3 launcher UI release notes and verification. |

## Start here

| I want to… | Open |
| --- | --- |
| Understand what this build is, v1 vs v2.0 vs v2.1, and the risks | `README.md` § 1 |
| Change any ad setting right now (live, no rebuild) | `FIREBASE_PARAMETERS.md` § 4.2 |
| **Add or change an ad unit id (one page, exact fields)** | `WHERE_TO_ADD_AD_IDS.md` |
| Understand the named Firestore layout | `FIREBASE_PARAMETERS.md` § 1, `README.md` § 5 |
| Use ad-unit pools (1…N IDs per format/slot) | `README.md` § 3.5, `FIREBASE_PARAMETERS.md` § 3.3 |
| Configure full-screen failover (app-open → interstitial → …) | `README.md` § 3.5, `FIREBASE_PARAMETERS.md` § 3.1 |
| Find a specific ad placement / position | `FIREBASE_PARAMETERS.md` § 2.4–2.5 |
| Rebuild / reinstall the APK | `README.md` § 4 |
| Recover from a bad config edit | `FIREBASE_PARAMETERS.md` § 5 |
| See what changed recently and why | `changes/` (latest folder) |
| Verify the crypto implementations agree | `FIREBASE_PARAMETERS.md` § 4.4 |

## Top level

| Path | Kind | Purpose |
| --- | --- | --- |
| `README.md` | doc | Overview: v1/v2.0/v2.1 comparison, encryption design, ad-unit pools, full-screen chains, resolution order, build, operating, file map, verification checklist, policy warning. |
| `WHERE_TO_ADD_AD_IDS.md` | doc | One-page map of the only two fields that accept an ad unit id, the pool/failover rules, hard validation rules, and how to verify. |
| `FIREBASE_PARAMETERS.md` | doc | Recovery sheet: named Firestore layout, compact `p` envelope, full config schema (32 fields, `ad_units` pools, 42 `placements`, chains), CLI/seed workflows, rollback, limitations. |
| `INDEX.md` | doc | This file — the index of the folder. |
| `firebase.json` | config | Firebase CLI wiring: Flutter platforms, **Firestore rules for the named `default` database**, Remote Config template. |
| `firestore.rules` | config | Firestore security rules: public read of `adfarm_config/*`, `adfarm_manifest/*`, `adfarm_examples/*`, `ad_config/*`; no client writes (deployed). |
| `remoteconfig.template.json` | config | 37-parameter Remote Config template — the **last-resort** configuration source. |
| `pubspec.yaml` / `pubspec.lock` | config | Flutter dependencies (`cloud_firestore`, `firebase_core`, `firebase_remote_config`, `google_mobile_ads`, `cryptography`, …); version `3.0.0+5`. |
| `.gitignore`, `.metadata`, `analysis_options.yaml` | meta | Standard Flutter project metadata. |

## `firestore/`

| Path | Purpose |
| --- | --- |
| `firestore/ad_config_v2.json` | **Source of truth for v2/v2.1.** 32 top-level settings, `ad_units` (10 keys, string or pool), 42 `placements` (`enabled` / `format` / `ad_unit` / `position` / `frequency`), `aggressive_launch_chain`, `aggressive_home_chain`. Edit this, then run `tool/seed_firestore.py`. |
| `firestore/ad_config_main.json` | v1 seed document (`ad_config/main`), kept for the v1 line. Not used by v2 seeding. |

## `tool/`

| Path | Purpose |
| --- | --- |
| `tool/seed_firestore.py` | Writes the whole named Firestore bundle via REST using the local Firebase CLI login (self-refreshing OAuth, never prints tokens): live encrypted config, compatibility mirror, v2.0 legacy envelope, plaintext fallback, `adfarm_manifest/*`, `adfarm_examples/*`. Flags: `--get`, `--raw`, `--dry-run`, `--plaintext`, `--legacy-envelope`, `--collection`, `--document`, `--project`, `--config`. |
| `tool/verify_v2_crypto.dart` | Decrypts a payload with the app's own `AdCrypto`; prints field/placement/unit counts, key id, and both chains. Used to prove the Dart and Python crypto agree. |

## `lib/` — application code

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | Entry point: Firebase init → consent → `RemoteAppConfig.initialize()` (Firestore listener) → app. |
| `lib/app.dart` | Downloader app shell: tabs, bottom banner per tab, theme from remote config. |
| `lib/config/remote_app_config.dart` | **Configuration facade.** Four-source ordered fallback (`adfarm_config/v2_1_live_encrypted` → `ad_config/main_v2` → `adfarm_config/v1_plaintext_fallback` → `ad_config/main`), compact `p` unwrap, Remote Config fallback, validation/clamps, kill switches, `PlacementConfig`, 42 known placements, `adUnitPool()` / `placementAdUnits()`, the full-screen chains, `firestoreDatabaseId = 'default'`, source logging. |
| `lib/config/ad_crypto.dart` | AES-256-GCM + PBKDF2-HMAC-SHA256 (120 000 rounds). Must stay identical to `tool/seed_firestore.py`. |
| `lib/ads/ad_units.dart` | Pool engine: `plan()`, `pick(format, attempt)`, session-sticky rotation, attempt-indexed failover inside one load, no failure benching (`markFailed` / `markLoaded` are diagnostics only), placement pool → format pool → `--dart-define` → demo unit. |
| `lib/ads/aggressive_ad_controller.dart` | Full-screen orchestration: chain iteration, bounded retry, load-failure marking, app-launch/home-return/cold-start triggers, per-placement overrides, timeout, suppression. |
| `lib/ads/ad_banner.dart` | Banner widget: per-placement `format` (adaptive/inline/fixed) + unit, bounded (max 3) pool failover, parent-width aware. |
| `lib/ads/native_ad_card.dart` | Native card: per-placement `format` (native/native_video) + unit, bounded pool failover. |
| `lib/ads/ad_policy.dart` | Placement name constants (`AdPlacement`), full-screen gap gate, frequency caps. |
| `lib/ads/ad_consent_manager.dart` | UMP consent; ads return `null` until consent. |
| `lib/ads/interstitial_manager.dart` | Normal (non-aggressive) interstitial policy. |
| `lib/ads/app_open_manager.dart` | Normal (non-aggressive) app-open policy. |
| `lib/screens/launcher_screen.dart` | The launcher: launch interception, drawer with **dynamic native positions**, home banner **inline/top/bottom**, quick tiles with **dynamic native position**, cached app list, Home-role prompt. |
| `lib/screens/home_screen.dart` | Downloader home (headline, shortcuts, native card). |
| `lib/screens/apps_screen.dart` | In-app Apps tab — launches also route through the aggressive controller. |
| `lib/screens/browser_screen.dart` | Built-in browser. |
| `lib/screens/downloads_screen.dart` / `library_screen.dart` | Remaining download/library tabs. |
| `lib/screens/settings_screen.dart` | Settings: "Refresh Firestore configuration" showing the live source, encryption tile, version `2.1.1`. |
| `lib/screens/ad_test_lab_screen.dart` | Debug "test all ad formats" lab. |
| `lib/platform/app_platform.dart` | App enumeration bridge + 60s cache, `cachedApps`, `shouldRefreshApps`. |
| `lib/platform/home_role_prompt.dart` | Default-Home prompt logic. |
| `lib/data/app_database.dart` | Local preferences store. |
| `lib/widgets/installed_app_icon.dart` | Decode-size-limited icon rendering. |
| `lib/widgets/section_heading.dart` | Shared heading widget. |
| `lib/firebase_options.dart` | Generated Firebase options (project `__FIREBASE_PROJECT__`, database `default`). |

## `android/` — Android project

| Path | Purpose |
| --- | --- |
| `android/app/build.gradle.kts` | Release minify/R8 + `proguard-rules.pro`; AdMob app-id demo fallback. |
| `android/app/proguard-rules.pro` | Keeps Room/WorkManager classes (`WorkDatabase_Impl` …) — fixes the release startup crash. |
| `android/app/google-services.json` | Firebase config for `__FIREBASE_PROJECT__`. |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Background app enumeration, 60s cache, per-package icon cache. |
| `android/app/src/main/kotlin/.../LauncherActivity.kt` | Home launcher activity. |
| `android/app/src/main/kotlin/.../DownloaderNativeAdFactory.kt` | Native ad view factory (compact CTA as `TextView`). |
| `android/app/src/main/res/layout/downloader_native_ad.xml` | Native ad layout (flex MediaView, compact CTA). |
| `android/app/src/main/res/drawable/native_ad_cta.xml` | CTA background drawable. |
| `android/app/src/main/AndroidManifest.xml` | Manifest: Home role, launcher activities, permissions. |

## `changes/` — change archives

| Path | Purpose |
| --- | --- |
| `changes/README.md` | Index of every change set, oldest first. |
| `changes/2026-11-14-firestore-ad-config/` | Change set 1: Firestore-first dynamic ad configuration (v1 line). |
| `changes/2026-11-14-github-release-publish/` | Change set 2: private repo + GitHub Release publication policy. |
| `changes/2026-11-14-v2.1-pools-named-firestore/` | **Change set 3 (current):** v2.0 encryption, v2.1 ad-unit pools + full-screen chains, compact single-field envelope, named Firestore layout, docs, APKs, releases; v3.0.0 removes the failure cooldown and picks pool entries by attempt index. |

## `artifacts/` — release builds (not committed)

| Path | Purpose |
| --- | --- |
| `artifacts/README.md` | Release asset table, exact sizes/sha256, verify + rebuild instructions. |
| `artifacts/app-release-v2.0.0.apk` | v2.0 build — GitHub Release asset `v2.0.0-adfarm`. Gitignored on purpose. |
| `artifacts/app-release-v3.0.0.apk` | v3.0.0 build — GitHub Release asset `v3.0.0-adfarm` (latest). Gitignored on purpose. |
| `artifacts/app-release-v2.1.0.apk` | v2.1.0 build — GitHub Release asset `v2.1.0-adfarm`. Gitignored on purpose. |

## Generated / ignored

`build/`, `.dart_tool/`, `android/.gradle/`, `.flutter-plugins-dependencies`,
`local.properties`, `tool/__pycache__/` — build outputs and machine-local state;
gitignored. `artifacts/*.apk` is deliberately gitignored: large binaries live on
GitHub Releases, never in git history.


## v3 launcher UI

`lib/screens/launcher_screen.dart` contains the A–Z app-grid drawer, right-side fast-scroll rail, grouped Android-style Quick Tiles, and home at-a-glance widget. `lib/platform/app_platform.dart` and `MainActivity.kt` provide battery/storage shortcuts.
