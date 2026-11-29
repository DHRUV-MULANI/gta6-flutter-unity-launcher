# New app migration guide — v5.1.1 launcher kit

This guide covers moving the full v5.1.1 feature stack out of `the source app`
and into a new app with a new package ID, Firebase project, Firestore database,
AdMob IDs and encryption keys.

Baseline: `the source app` version `5.1.1+18`, commit
`2368e9a5924051ac86815f12acba7e24e2f75f64`.

Nothing in this guide changes the source app or any shipping release.

---

## 0. v5.1.1 features included

| Feature | Code / document |
| --- | --- |
| HOME gate and launcher | `lib/platform/home_role_gate.dart`, `lib/screens/launcher_screen.dart`, `MainActivity.kt`, `LauncherActivity.kt`, manifest aliases |
| Downloader, browser, apps, library, settings | `lib/screens/*.dart` |
| Ad-unit pools and failover | `lib/ads/ad_units.dart`, `lib/config/remote_app_config.dart` |
| One full-screen controller | `lib/ads/aggressive_ad_controller.dart` |
| Resume ads + rewarded rotation | `adfarm_resume_override/v502_chain` |
| All-trigger ad control | `adfarm_ads_override/v510_controls` |
| First-run overview ads | `adfarm_onboarding_ads/v511_overview_controls`, `lib/onboarding/onboarding_flow.dart` |
| Onboarding + 8 languages + permission guide | `lib/onboarding/*`, `assets/permission_guide/*`, `assets/controller.jpg` |
| Semantic private analytics | `lib/analytics/app_analytics.dart`, `app_events` |
| Post-HOME overlay permission + shortcut | `lib/platform/overlay_permission_controller.dart`, `HomeOverlayService.kt` |
| Persistent HOME setup notification | `lib/platform/home_setup_notifier.dart`, Kotlin notification channels |
| Theme-safe launcher/onboarding UI | pinned dark `Theme` in `launcher_screen.dart`, `onboarding_flow.dart`, `main.dart` |
| Neutral export theme | `lib/theme/launcher_theme.dart`, `theme_*_hex` Firestore keys |
| Blank/test ad defaults | `config.env.example`, `scripts/apply_launcher_kit.py` test fallback |
| Runtime AdMob app ID | `--dart-define=USE_NEXT_GEN_SDK=true`, `admob_app_id` in Firestore |
| Encrypted config fallback | `lib/config/ad_crypto.dart`, `tool/seed_firestore.py`, `p` field |
| Plaintext authoritative override | `adfarm_override/live_config` |

---

## 1. Decide these first

Fill `config.env` from `config.env.example` before applying the kit:

| Value | Example |
| --- | --- |
| `PACKAGE_ID` | `com.example.mylauncher` |
| `KOTLIN_PACKAGE` | same as package ID |
| `CHANNEL_NAME` | `com.example.mylauncher/platform` |
| `APP_LABEL_LOCKED` | label before HOME grant |
| `APP_LABEL_UNLOCKED` | shipped application label after HOME grant |
| `FIREBASE_PROJECT` | new Firebase project id |
| `FIREBASE_PROJECT_NUMBER` | from `google-services.json` |
| `FIREBASE_ANDROID_APP_ID` | `mobilesdk_app_id` from `google-services.json` |
| `FIREBASE_DATABASE_ID` | `default` |
| `ADMOB_APP_ID` | your app ID; manifest fallback only in v5 |
| `AD_UNIT_*` | your live unit IDs |
| `ENC_KEY_ID`, `ENC_PASSPHRASE`, `ENC_SALT`, `ENC_ITERATIONS` | generated per app |

Never reuse the source app's package, channel, project, keys or ad IDs. Blank
ad IDs are replaced with Google test IDs by the apply script; use live IDs only
in production. See `PROJECT_DIFFERENCES.md`.

---

## 2. Target layout after applying

```
NEW_APP/
  lib/
    main.dart                     <- merged example
    app.dart                      <- merged example
    firebase_options.dart         <- regenerate, never copy
    config/
      ad_crypto.dart              <- new keys
      remote_app_config.dart      <- Firestore facade
    ads/
      ad_banner.dart
      ad_consent_manager.dart
      ad_policy.dart
      ad_units.dart
      aggressive_ad_controller.dart
      app_open_manager.dart
      interstitial_manager.dart
      native_ad_card.dart
    analytics/app_analytics.dart
    onboarding/app_strings.dart
    onboarding/onboarding_flow.dart
    platform/
      app_platform.dart
      home_role_gate.dart
      home_role_prompt.dart
      home_setup_notifier.dart
      overlay_permission_controller.dart
    screens/*.dart
    data/app_database.dart
    theme/launcher_theme.dart
    widgets/*.dart
  android/app/src/main/
    AndroidManifest.xml           <- merged example
    kotlin/<KOTLIN_PACKAGE_AS_PATH>/
      MainActivity.kt
      LauncherActivity.kt
      DownloaderNativeAdFactory.kt
      HomeOverlayService.kt
    res/values/strings.xml        <- merged example
    res/mipmap-*/
  assets/
    app_logo.png
    app_logo_downloader.png
    controller.jpg
    gate_background.png
    permission_guide/*.png
  firestore/
    ad_config_v2.json
    ad_config_main.json
  firestore.rules
  firebase.json
  remoteconfig.template.json
  tool/
    seed_firestore.py
    adfarm_crypto.py
    verify_v2_crypto.dart
  build_v5_release.sh             <- merged example
  LAUNCHER_KIT_SOURCE_TAG.txt
  LAUNCHER_TEMPLATE_VERSION.txt
  LAUNCHER_KIT_APPLY_REPORT.txt
```

Do not copy `build/`, `.dart_tool/`, `play_assets/`, APKs, ZIPs,
`privacy_policy.html`, `local.properties` or generated Firebase files.

---

## 3. Package and channel rename

The apply script handles most of this. Verify manually:

| Location | Expected |
| --- | --- |
| `android/app/build.gradle.kts` | `namespace` and `applicationId` = `PACKAGE_ID` |
| Kotlin folders | `android/app/src/main/kotlin/<KOTLIN_PACKAGE_AS_PATH>` |
| Kotlin package declarations | `KOTLIN_PACKAGE` |
| `AndroidManifest.xml` | activity/alias/service names use `KOTLIN_PACKAGE` |
| `MainActivity.kt` | `CHANNEL` = `CHANNEL_NAME`, `OWN_PACKAGE` = `PACKAGE_ID` |
| `lib/platform/app_platform.dart` | `_channel` = `CHANNEL_NAME`, `ownPackageName` = `PACKAGE_ID` |
| `DownloaderNativeAdFactory.kt` | `import <PACKAGE_ID>.R` |
| `lib/screens/launcher_screen.dart` | own-package filter = `PACKAGE_ID` |

A channel mismatch is the classic silent failure: role checks stay false and
the gate never unlocks.

---

## 4. Firestore: full new database setup

1. Create the Firebase project.
2. Add an Android app with the new package ID.
3. Download `android/app/google-services.json`.
4. Generate options:

   ```
   flutterfire configure \
     --project "$FIREBASE_PROJECT" \
     --android-package-name "$PACKAGE_ID" \
     --platforms android
   ```

5. Create the named database. Current tooling expects `default`:

   ```
   firebase firestore:databases:create default \
     --project "$FIREBASE_PROJECT" \
     --location asia-south1 --edition standard
   ```

6. Deploy rules:

   ```
   firebase deploy --only firestore:rules --project "$FIREBASE_PROJECT"
   ```

7. Seed the encrypted fallback with fresh keys (section 5).

8. Create these console-editable documents:

### `adfarm_override/live_config`

Authoritative plaintext config. Includes ad units, placements, theme,
branding, launcher settings, overlay permission fields, and runtime
`admob_app_id`. Keep `ads_enabled` intentional for review.

### `adfarm_resume_override/v502_chain`

```
override_enabled: true
version: "5.0.2"
resume_ad_enabled: true
resume_ad_chain: [app_open, rewarded, interstitial, rewarded_interstitial]
resume_rewarded_every: 3
resume_ad_cooldown_seconds: 8
```

### `adfarm_ads_override/v510_controls`

Seven triggers: `startup`, `app_launch`, `home_return`, `resume`,
`swipe_to_google`, `swipe_to_home`, `swipe_to_widgets`. Each trigger supports
`enabled`, `ad_type`/`format`, `chain`, `cooldown_seconds`, `max_ads`,
`rewarded_every`. Global keys: `override_enabled`, `ads_enabled`,
`ad_timeout_seconds`, `gap_between_ads_seconds`, `max_ads_per_trigger`.

### `adfarm_onboarding_ads/v511_overview_controls`

Pages `page_0`…`page_4` with `enabled`, `ad_type`/`format`, `chain`,
`cooldown_seconds`, `max_ads`. Global keys: `override_enabled`,
`ads_enabled`, `ad_timeout_seconds`, `gap_between_ads_seconds`,
`max_ads_per_page`, `show_on_open`.

### `app_events`

Private analytics collection. Rules allow app-create, console-owner read only.
No Google Analytics or third-party SDK.

---

## 5. Encryption keys and runtime decryption

### Key material

Current kit uses placeholders. Generate unique values per derived app:

```
openssl rand -hex 32     # ENC_PASSPHRASE
openssl rand -hex 16     # ENC_SALT
# ENC_KEY_ID = "<app>-key-1"
# ENC_ITERATIONS = 120000
```

The apply script writes the same values into:

- `lib/config/ad_crypto.dart`: `keyId`, `iterations`, `_passphrase`, `_salt`
- `tool/seed_firestore.py`: `ENC_KEY_ID`, `ENC_ITERATIONS`, `ENC_PASSPHRASE`, `ENC_SALT`
- `tool/adfarm_crypto.py`: `KEY_ID`, `ITERATIONS`, `PASSPHRASE`, `SALT`

Do not edit only one file. Key rotation requires an APK rebuild.

### Runtime source order

`lib/config/remote_app_config.dart` reads:

1. `adfarm_override/live_config` — plaintext, authoritative
2. `adfarm_config/v2_1_live_encrypted` — encrypted `p` fallback
3. `adfarm_config/v1_plaintext_fallback`
4. `ad_config/main`
5. Remote Config template
6. bundled defaults

Three additional live snapshot listeners read independently:

- `adfarm_resume_override/v502_chain`
- `adfarm_ads_override/v510_controls`
- `adfarm_onboarding_ads/v511_overview_controls`

For encrypted sources, `_applyFirestoreData` reads `p` and calls
`AdCrypto.decryptPayload(payload)`. PBKDF2-HMAC-SHA256 derives the 256-bit key,
AES-256-GCM decrypts `base64(nonce || ciphertext || tag)`, and the resulting
config is merged over the defaults. `ad_units` and `placements` are deep-merged.
Console edits apply without reinstall.

### Manual inspection

```
python3 tool/adfarm_crypto.py -d /path/to/p_blob.txt -o decrypted.json
python3 tool/seed_firestore.py --project "$FIREBASE_PROJECT" --get
python3 tool/seed_firestore.py --project "$FIREBASE_PROJECT" --get --raw
dart tool/verify_v2_crypto.dart
```

Never hand-edit `p`; the GCM tag will fail.

---

## 6. Ads in v5.1.1

- The AdMob application ID comes from Firestore `admob_app_id` at runtime with
  `USE_NEXT_GEN_SDK=true`. Build with `build_v5_release.sh`; do not pass
  `-PADMOB_APPLICATION_ID`.
- All full-screen ads are owned by `AggressiveAdController`, so a resume shows
  one ad, not two.
- `adfarm_ads_override/v510_controls` wins while enabled. Deleting it or
  setting `override_enabled=false` falls back to the main config and resume chain.
- `adfarm_onboarding_ads/v511_overview_controls` is independent of launcher ads.
- Demo IDs are not production IDs. Never ship them.

---

## 7. On-device verification

Follow the kit's `AI_READ_ME_FIRST.md` section 8 plus:

1. Fresh install with HOME role unset: full-screen gate appears immediately.
2. Grant HOME: gate unlocks; app stays in front; no flash back to OEM home.
3. Press Home three times: `LauncherActivity` stays foreground.
4. Remove HOME role: gate returns.
5. Onboarding: intro, features, 8 languages, five permission-guide slides.
6. Fifth guide slide shows your own controller screenshot.
7. Overview page change fires `ad_trigger` then `ad_shown` when enabled.
8. Edit `v511_overview_controls` live and verify next page uses new value.
9. Resume from Recents/notification: one ad, then original screen.
10. Failover: when first format has no fill, next chain format shows.
11. Overlay prompt appears only after HOME grant and configured delay.
12. Overlay notification opens the app; no ads are drawn over other apps.
13. `app_events` contains semantic events, no raw pointer coordinates.
14. `flutter analyze` has no errors.

---

## 8. Final checklist

- [ ] Package, channel, Kotlin path and Gradle IDs updated everywhere.
- [ ] Firebase files regenerated, not copied.
- [ ] Firestore database `default` created; rules deployed for all collections.
- [ ] Five Firestore config/analytics documents seeded.
- [ ] Encryption constants match in Dart and both Python tools.
- [ ] Encrypted fallback reseeded; plaintext override authoritative.
- [ ] Own AdMob app ID and unit IDs used; no demo IDs in production.
- [ ] Branding images and icons replaced.
- [ ] Play listing describes launcher, downloader, ads and overlay shortcut honestly.
- [ ] No reviewer detection or review-time hiding.
- [ ] All on-device checks pass.
