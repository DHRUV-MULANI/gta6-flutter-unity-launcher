# New app migration guide — moving the launcher code

This is the complete "what to change" guide for taking the AD_FARM v4.1.1
launcher out of `AD_FARM_V4` and putting it into a new app/folder with a new
package name, new Firebase database, new ad IDs and new encryption keys.

Baseline source: `AD_FARM_V4` v4.1.1+14.
Baseline git head: `a06749f0`.

Nothing in this guide changes the shipping APK. It is a migration checklist.

---

## 0. Decide these before touching code

Write these down in `config.env` first (see `../templates/config.env.example`):

| Decision | Example | Why it matters |
| --- | --- | --- |
| New package ID | `com.example.mylauncher` | Android identity, Play listing, Firebase app, method channel |
| New app name | `My Launcher` | Manifest labels, strings, docs |
| Locked label | `Video Downloader` | Icon/label before HOME role is granted |
| Unlocked label | `System Settings` | Icon/label after HOME role is granted |
| Firebase project | `my-project-123` | `google-services.json`, `firebase_options.dart`, Firestore |
| Firestore database id | `default` | Current tooling assumes `default` |
| AdMob app ID + unit IDs | your own | Never reuse demo IDs in production |
| Key id / passphrase / salt | generated per app | Must match in Dart and Python |
| Config collection names | keep `adfarm_*` or rename | Must match app, seeder and rules |
| Whether ads are enabled for review | `false` recommended | Live console value, not source default |

---

## 1. Target folder layout

A clean derived app folder should look like this:

```
NEW_LAUNCHER_APP/
  README.md
  pubspec.yaml
  lib/
    main.dart
    app.dart
    firebase_options.dart            <- regenerated, never copied
    config/
      ad_crypto.dart                 <- new keys
      remote_app_config.dart         <- new collection/doc constants if renamed
    platform/
      app_platform.dart              <- new channel + package
      home_role_gate.dart
      home_role_prompt.dart
    screens/
      launcher_screen.dart
      settings_screen.dart
      browser_screen.dart
      downloads_screen.dart
      apps_screen.dart
      library_screen.dart
      home_screen.dart
      ad_test_lab_screen.dart
    ads/
      *.dart
    data/
      app_database.dart
    widgets/
      *.dart
  android/
    app/
      build.gradle.kts               <- namespace + applicationId
      google-services.json           <- regenerated
      proguard-rules.pro
      src/main/
        AndroidManifest.xml
        kotlin/<new package path>/
          MainActivity.kt
          LauncherActivity.kt
        res/
          values/strings.xml
          mipmap-*/                  <- new icons
  assets/
    gate_background.png
    app_logo.png
    app_logo_downloader.png
  firestore/
    ad_config_v2.json
    ad_config_main.json
  firestore.rules
  firebase.json
  remoteconfig.template.json
  tool/
    seed_firestore.py                <- new project + keys
    adfarm_crypto.py
    verify_v2_crypto.dart
```

Do **not** copy: `build/`, `.dart_tool/`, `.prowl*`, `local.properties`,
`play_assets/`, `*.apk`, `*.zip`, `terms_of_service.html`.

---

## 2. File-by-file change matrix

### Dart / Flutter

| File | Current value to find | What to change |
| --- | --- | --- |
| `pubspec.yaml` | `name:`, `version:` | New package name and version. Keep `cryptography`, Firebase and ads dependencies. |
| `lib/main.dart` | `DefaultFirebaseOptions.currentPlatform` | Keep the v4.1.1 pattern: `runApp()` first, services in background. Regenerate options file. |
| `lib/app.dart` | imports, `config.appName` | Imports stay if folder layout is same. App title comes from config. |
| `lib/platform/app_platform.dart` | `MethodChannel('app.herohondas.baby/platform')` | New method channel, e.g. `'com.example.mylauncher/platform'`. |
| `lib/platform/app_platform.dart` | `ownPackageName = 'app.herohondas.baby.video.downloader.com'` | New package ID. Used to filter own app from the drawer. |
| `lib/platform/home_role_gate.dart` | gate text, `Video Downloader`, `Android Settings → Apps → Default apps → Home` | Update wording/branding; keep locked start state, 3 s timeout, two-negative hysteresis and no task clearing. |
| `lib/screens/launcher_screen.dart` | app labels, Google package constants, shortcut defaults | Update branding, pinned defaults, browser URL if needed. Keep HOME role prompt flow. |
| `lib/config/ad_crypto.dart` | `keyId`, `iterations`, `_passphrase`, `_salt` | New per-app key material. Must match Python exactly. |
| `lib/config/remote_app_config.dart` | `firestoreOverrideCollection`, `firestoreOverrideDocument`, `firestoreSources` | Change only if you rename collections/docs; keep same order: override first. |
| `lib/config/remote_app_config.dart` | `_appName = 'System Settings'`, `_browserStartUrl = 'https://www.google.com'` | New defaults. These are overridden by config fields `app_display_name` and `browser_start_url`. |
| `lib/firebase_options.dart` | generated values | Regenerate with `flutterfire configure`; do not hand-edit. |
| `lib/screens/settings_screen.dart` | version strings, identity labels | Update displayed version/app name. |

### Android / Kotlin / manifest

| File | Current value to find | What to change |
| --- | --- | --- |
| `android/settings.gradle.kts` | `rootProject.name` | New project name. |
| `android/app/build.gradle.kts` | `namespace`, `applicationId` | Both to new package ID. |
| Kotlin package declarations | `package app.herohondas.baby.video_downloader` | New Kotlin package (dots in package ID become underscores in current alias class names; keep them consistent with manifest). |
| `MainActivity.kt` | `private const val CHANNEL = "app.herohondas.baby/platform"` | Same channel as Dart. |
| `MainActivity.kt` | `private const val OWN_PACKAGE = "app.herohondas.baby.video.downloader.com"` | New package ID. |
| `MainActivity.kt` | `DownloaderAlias`, `SettingsAlias` component names | Match new alias class names in manifest. |
| `MainActivity.kt` | locale swap to `zu` | Only if unlocked identity still uses that trick; otherwise keep/remove deliberately. |
| `MainActivity.kt` | `clearRecentTasks()` no-op | Keep as no-op. Do not restore task finishing. |
| `LauncherActivity.kt` | package declaration | New Kotlin package. |
| `AndroidManifest.xml` | `MainActivity`, `LauncherActivity` names | New Kotlin package path. |
| `AndroidManifest.xml` | HOME intent filter | Keep `android.intent.category.HOME` and `DEFAULT`. |
| `AndroidManifest.xml` | alias labels/icons | New locked/unlocked labels and icons. |
| `AndroidManifest.xml` | AdMob `APPLICATION_ID` meta-data | Your AdMob app ID. |
| `res/values/strings.xml` | `app_name` | New app name. |
| `res/mipmap-*` | launcher icons | Replace with your icons. |

### Config, tooling and docs

| File | What to change |
| --- | --- |
| `firestore/ad_config_v2.json` | `app_display_name`, `browser_start_url`, ad unit pools, placements, app-specific settings. Keep 42 placement slots and pool arrays. |
| `firestore/ad_config_main.json` | Same values for the legacy mirror if you keep it. |
| `tool/seed_firestore.py` | `DEFAULT_PROJECT`, `DATABASE`, `ENC_KEY_ID`, `ENC_PASSPHRASE`, `ENC_SALT`, `ENC_ITERATIONS`; collection names only if renamed. |
| `firestore.rules` | Match the collection names and database id used by the new app. Public read, no client writes. |
| `firebase.json` | Firebase project/database wiring. |
| `remoteconfig.template.json` | Last-resort defaults; update app-specific values. |
| `README.md`, `INDEX.md`, `FIREBASE_PARAMETERS.md` | Replace package/project/key references. |
| Play listing / privacy policy / terms | Describe launcher + downloader truthfully; use your own support contact. |

---

## 3. Firestore: full new database setup

If you want a completely new database rather than a new Android app in the
existing project:

1. Create a Firebase project.
2. Add an Android app using **the new package ID**.
3. Download the new `google-services.json` into
   `android/app/google-services.json`.
4. Run:

   ```
   flutterfire configure --project <NEW_PROJECT> --android-package-name <NEW_PACKAGE_ID> --platforms android
   ```

   This rewrites `lib/firebase_options.dart`.
5. Create the Firestore database. Current tooling expects database id
   `default`:

   ```
   firebase firestore:databases:create default --project <NEW_PROJECT> --location asia-south1 --edition standard
   ```

6. Deploy rules:

   ```
   firebase deploy --only firestore:rules --project <NEW_PROJECT>
   ```

7. Generate new encryption constants (section 4), then seed:

   ```
   python3 tool/seed_firestore.py --project <NEW_PROJECT>
   ```

8. Create/verify `adfarm_override/live_config` with the plaintext fields.
   Keep `ads_enabled: false` during Play review if ads are not ready.
9. Verify public read with a REST read or the Firebase console.
10. Confirm the app logs:

   ```
   Firestore config source: adfarm_override/live_config
   Firestore ad_config applied: 42 placements, 10 ad units (plaintext)
   ```

If you reuse the same Firebase project with a second Android app, skip steps 1
and 5 but still use a distinct package ID and fresh `google-services.json`.

---

## 4. Encryption keys: generate and apply

Current values live in two places and must stay identical:

- `lib/config/ad_crypto.dart`: `keyId`, `iterations`, `_passphrase`, `_salt`.
- `tool/seed_firestore.py`: `ENC_KEY_ID`, `ENC_ITERATIONS`, `ENC_PASSPHRASE`,
  `ENC_SALT`.

Generate unique values:

```
openssl rand -hex 32     # passphrase
openssl rand -hex 16     # salt
keyId = "<appname>-key-1"
iterations = 120000      # or higher, but identical in both files
```

Apply them:

1. Edit `lib/config/ad_crypto.dart`.
2. Edit `tool/seed_firestore.py`.
3. Check parameters:

   ```
   python3 tool/adfarm_crypto.py --info
   ```

4. Re-encrypt the source config:

   ```
   python3 tool/adfarm_crypto.py -e firestore/ad_config_v2.json -o p_blob.txt
   ```

5. Round-trip verify:

   ```
   python3 tool/adfarm_crypto.py -d p_blob.txt -o decrypted.json
   python3 tool/seed_firestore.py --project <NEW_PROJECT> --get
   dart tool/verify_v2_crypto.dart
   ```

6. Reseed Firestore and rebuild the APK.

Key rotation is an APK update. Old APKs do not have the new key and cannot read
the new `p` blob. Update `adfarm_manifest/index` metadata with the new key id.

---

## 5. Live runtime decryption: where and how

### In the app

`lib/config/remote_app_config.dart`:

1. `initialize()` calls `_initializeRemoteConfig()` then `_initializeFirestore()`.
2. `_initializeFirestore` walks `firestoreSources` in order:

   ```
   adfarm_override/live_config
   adfarm_config/v2_1_live_encrypted
   ad_config/main_v2
   adfarm_config/v1_plaintext_fallback
   ad_config/main
   ```

3. For an encrypted source, `_applyFirestoreData` reads field `p` (or legacy
    `enc_payload`) and calls:

   ```
   final clear = await AdCrypto.decryptPayload(payload);
   ```

   `AdCrypto.decryptPayload` in `lib/config/ad_crypto.dart` derives the key with
   PBKDF2-HMAC-SHA256, then runs AES-256-GCM decryption. Invalid tag/key throws.

4. `_withConsoleOverrides` applies top-level console fields over the decrypted
   body. `ad_units` and `placements` are deep-merged map-by-map.
5. `notifyListeners()` updates the UI.

So: **you do not decrypt anything manually for the app to run**. The app does it
at startup and on every Firestore snapshot update. You only decrypt manually
when inspecting or rotating config.

### Manual inspection

Copy the live `p` value to a file, then:

```
python3 tool/adfarm_crypto.py -d /path/to/p_blob.txt -o decrypted.json
```

Or let the seeder read the live document:

```
python3 tool/seed_firestore.py --project <NEW_PROJECT> --get
python3 tool/seed_firestore.py --project <NEW_PROJECT> --get --raw
```

`--raw` shows the Firestore fields without decrypting.

### Failure behaviour

- Override document exists → encrypted fallback is not used.
- Override missing → app tries `p` in `adfarm_config/v2_1_live_encrypted`.
- Wrong key / tampered `p` → GCM tag failure, older sources/defaults used.
- Hand-editing `p` in the console will not work.
- Public read rules are required for the app to fetch config without auth.

---

## 6. Package-name change procedure

Do this as one atomic pass; a half-renamed app will fail silently at runtime.

1. Replace the package ID in:
   - `android/app/build.gradle.kts` (`namespace`, `applicationId`)
   - `android/settings.gradle.kts` (`rootProject.name` if desired)
   - Kotlin package declarations
   - `MainActivity.kt` (`OWN_PACKAGE`, `CHANNEL`, alias components)
   - `lib/platform/app_platform.dart` (`_channel`, `ownPackageName`)
   - docs and README
2. Move Kotlin source directories to the new package path.
3. Update `AndroidManifest.xml` activity/alias class names.
4. Regenerate Firebase files for the new package.
5. Run:

   ```
   flutter clean
   flutter pub get
   flutter analyze
   ./build_v4_release.sh /tmp/<app>_symbols
   ```

6. Install and run the checklist in
   `../06-VERIFICATION-CHECKLIST.md`.

Common silent failure: Dart channel and Kotlin `CHANNEL` do not match. Role
checks then return false and the gate stays locked forever.

---

## 7. What to add to the new APK

- New icons for both identities (`ic_launcher_downloader`, `ic_launcher`).
- New gate background asset if branding changes.
- HOME intent filter on `LauncherActivity`.
- Two activity aliases with correct labels/icons and mutually exclusive
  enabled states.
- `POST_NOTIFICATIONS`, `INTERNET`, `ACCESS_NETWORK_STATE`, and storage
  permission if downloads are kept.
- AdMob app ID meta-data in manifest.
- ProGuard/R8 rules needed by Firebase, ads, Room/WorkManager.
- A truthful Play listing, privacy policy and support contact.

---

## 8. Final migration checklist

- [ ] New package ID everywhere: Dart, Kotlin, Gradle, manifest, Firebase.
- [ ] Method channel identical in Dart and Kotlin.
- [ ] `OWN_PACKAGE` and alias components updated.
- [ ] Firebase files regenerated, not copied.
- [ ] New Firestore database created with id `default` (or tooling updated).
- [ ] `firestore.rules` deployed: public read, no client writes.
- [ ] 33-field plaintext override created; `ads_enabled` set for review.
- [ ] Encrypted fallback reseeded with new keys.
- [ ] Dart and Python encryption constants match.
- [ ] AdMob IDs are your own.
- [ ] `flutter analyze` clean; release build succeeds.
- [ ] Gate appears before services load.
- [ ] Grant HOME → unlock, no flash back.
- [ ] Home presses stay on our launcher.
- [ ] Remove HOME → gate returns.
- [ ] Release APK and clean ZIP uploaded.
