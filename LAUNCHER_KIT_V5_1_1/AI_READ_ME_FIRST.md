# AI READ ME FIRST — LAUNCHER_KIT_V5_1_1

This is the complete v5.1.1 launcher/feature kit extracted from
`the source app` at commit `2368e9a5924051ac86815f12acba7e24e2f75f64`.

Source tag metadata is in `SOURCE_TAG.txt`. Template version is `5.1.1`.

Do **not** decompile an APK. Do **not** copy files directly from `the source app`.
Copy only from this kit.

---

## 1. What is included

This kit includes the full v5.1.1 feature stack, not just the HOME gate:

- HOME-role gate and launcher UI
- downloader, browser, apps, library, settings screens
- ad-unit pools, failover and all full-screen ad controllers
- v5.0.2 resume ads: `AggressiveAdController` owns all full-screen ads
- v5.1.0 all-trigger Firestore controls: `adfarm_ads_override/v510_controls`
- v5.1.0 semantic private analytics: `app_events`
- v5.1.0 post-HOME overlay permission + tappable foreground shortcut
- v5.1.0 persistent HOME-setup notification
- v5.1.0 theme-safe launcher/onboarding UI
- v5.1.1 first-run overview ads: `adfarm_onboarding_ads/v511_overview_controls`
- v5.0.1 runtime AdMob app ID from Firestore (next-gen GMA SDK)
- v5.0.1 onboarding: intro, features, 8-language picker, permission guide
- neutral violet/teal theme in `lib/theme/launcher_theme.dart`
- blank ad IDs by default; apply script substitutes Google test ads
- AES-256-GCM encrypted config fallback with plaintext override
- Firestore seeding/encryption tooling and rules

`DOCS/` contains the migration guide, project-difference table and sanitized
v5 release notes. `EXPORT_CHECKLIST.md` is the final clean-export check.

---

## 2. What the user wants

The user pastes this `LAUNCHER_KIT_V5_1_1` folder into the root of another
Flutter Android app, then says:

> Read LAUNCHER_KIT_V5_1_1/AI_READ_ME_FIRST.md and apply the v5 launcher to this app.

Your job:

1. Read this file.
2. Read `FILE_MAP.md`.
3. Read `DOCS/PROJECT_DIFFERENCES.md`, `DOCS/NEW_APP_MIGRATION.md` and
   `EXPORT_CHECKLIST.md`.
4. Create/fill `LAUNCHER_KIT_V5_1_1/config.env` from the target app values.
5. Run `scripts/apply_launcher_kit.py`.
6. Verify with section 8.
7. Report copied files, proposed files and remaining human work.

Do not blindly overwrite host-app files. Follow the merge rules.

---

## 3. Folder meanings

```
LAUNCHER_KIT_V5_1_1/
  AI_READ_ME_FIRST.md          <- this file
  FILE_MAP.md                  <- every kit file -> target path
  EXPORT_CHECKLIST.md          <- final clean-export check
  SOURCE_TAG.txt               <- source commit/version; preserve in generated app
  TEMPLATE_VERSION             <- 5.1.1
  config.env.example           <- all values you must fill
  config.env                   <- create this; not shipped with real values
  dropin/                      <- launcher-owned files; safe to copy/overwrite
  merge/                       <- app-owned files; NEVER blindly overwrite
  scripts/apply_launcher_kit.py <- does the copying safely
  DOCS/                        <- sanitized release notes + migration guide
```

`dropin/` files are owned by the launcher. Existing target files are backed up
under `.launcher_kit_backup/<timestamp>/` before replacement.

`merge/` files are owned by the host app. Existing files are left alone and a
`.launcher-kit-proposed` copy is written unless `--new-app` or `--force` is used.
Firebase files and `GeneratedPluginRegistrant.java` are never overwritten.

---

## 4. Fill config.env

Create `config.env` from `config.env.example`.

Derive values from the target app where possible:

| Key | Source |
| --- | --- |
| `APP_NAME` | target app name / `strings.xml` |
| `APP_LABEL_LOCKED` | label before HOME role grant |
| `APP_LABEL_UNLOCKED` | shipped application label / label after HOME role grant |
| `PACKAGE_ID` | `android/app/build.gradle.kts` `applicationId` |
| `KOTLIN_PACKAGE` | Kotlin package declaration; usually same as `PACKAGE_ID` |
| `CHANNEL_NAME` | `<KOTLIN_PACKAGE>/platform`; must match Dart and Kotlin |
| `FIREBASE_PROJECT` | `google-services.json` `project_info.project_id` |
| `FIREBASE_PROJECT_NUMBER` | `google-services.json` `project_info.project_number` |
| `FIREBASE_ANDROID_APP_ID` | `google-services.json` `client[].client_info.mobilesdk_app_id` |
| `FIREBASE_DATABASE_ID` | `default` unless the app uses another named database |
| `ADMOB_APP_ID` | blank = Google test app ID; live value later from target AdMob/Firestore |
| `AD_UNIT_*` | blank = Google test units; target's own live IDs only for production |
| `ENC_*` | fresh values per app |

Generate keys:

```
openssl rand -hex 32    # ENC_PASSPHRASE
openssl rand -hex 16    # ENC_SALT
# ENC_KEY_ID: "<short-app-name>-key-1"
# ENC_ITERATIONS: 120000 (or higher, but identical in Dart and Python)
```

Ad IDs may be blank on purpose: the apply script fills them with Google's
official test IDs. Never leave `replace-with-generated-*`, `000000000000` or
identity placeholders unfilled. Do not invent a live ad unit ID.

---

## 5. Apply the kit

From the target app root:

```
python3 LAUNCHER_KIT_V5_1_1/scripts/apply_launcher_kit.py \
  --target . \
  --config LAUNCHER_KIT_V5_1_1/config.env
```

For a fresh Flutter scaffold whose generated files should be replaced:

```
python3 LAUNCHER_KIT_V5_1_1/scripts/apply_launcher_kit.py \
  --target . \
  --config LAUNCHER_KIT_V5_1_1/config.env \
  --new-app
```

To force-replace existing host-app merge files:

```
python3 LAUNCHER_KIT_V5_1_1/scripts/apply_launcher_kit.py \
  --target . \
  --config LAUNCHER_KIT_V5_1_1/config.env \
  --force
```

The script:

- copies `dropin/` into the target, relocating Kotlin files to `KOTLIN_PACKAGE`;
- replaces all placeholders from `config.env`;
- installs missing `merge/` examples;
- writes `.launcher-kit-proposed` for existing merge files unless
  `--new-app`/`--force`;
- keeps Firebase files and `GeneratedPluginRegistrant.java` untouched;
- writes `LAUNCHER_KIT_SOURCE_TAG.txt`, `LAUNCHER_TEMPLATE_VERSION.txt` and
  `LAUNCHER_KIT_APPLY_REPORT.txt` into the target root;
- creates timestamped backups.

Do not pass `--allow-placeholders` unless the user explicitly wants a
diagnostic scaffold.

---

## 6. Firebase and Firestore work still required

The kit cannot invent a Firebase project. After applying:

1. Regenerate `lib/firebase_options.dart`:

   ```
   flutterfire configure \
     --project "$FIREBASE_PROJECT" \
     --android-package-name "$PACKAGE_ID" \
     --platforms android
   ```

2. Download the new `android/app/google-services.json`.
3. Create/verify Firestore database id (`default` normally) and deploy rules:

   ```
   firebase deploy --only firestore:rules --project "$FIREBASE_PROJECT"
   ```

4. Generate new encryption constants and reseed the encrypted fallback:

   ```
   python3 tool/seed_firestore.py --project "$FIREBASE_PROJECT"
   ```

5. Create/verify these Firestore documents:

   | Document | Purpose |
   | --- | --- |
   | `adfarm_override/live_config` | authoritative plaintext config, runtime AdMob app ID, overlay fields |
   | `adfarm_config/v2_1_live_encrypted` | encrypted `p` fallback |
   | `adfarm_resume_override/v502_chain` | resume ad chain override |
   | `adfarm_ads_override/v510_controls` | seven full-screen ad triggers |
   | `adfarm_onboarding_ads/v511_overview_controls` | first-run overview ads |
   | `app_events` | private semantic analytics; app-create only |

6. Build with `./build_v5_release.sh /path/to/symbols`. It passes
   `--dart-define=USE_NEXT_GEN_SDK=true`; do not pass `-PADMOB_APPLICATION_ID`
   because v5 reads the live app ID from Firestore at runtime.

7. `ads_enabled` should be set for review intentionally. Never hide behaviour
   from reviewers or add reviewer detection.

See `DOCS/NEW_APP_MIGRATION.md` for the full guide.

---

## 7. Branding assets to replace

These are binary and cannot be placeholder-replaced:

- `assets/controller.jpg`
- `assets/permission_guide/*.png`
- `assets/app_logo*.png`
- `assets/gate_background.png`
- `android/app/src/main/res/mipmap-*/ic_launcher*.png`

Tell the user these still show AD_FARM branding and must be replaced for a
derived app. The code labels are placeholders, but the screenshots are not.

---

## 8. Verification checklist

- [ ] No `__[A-Z0-9_]+__` placeholders remain in target source files.
- [ ] No old package ID, channel, Firebase project, key id, passphrase, salt or
      demo/live AD_FARM ad IDs remain in target source files.
- [ ] `PACKAGE_ID` matches Gradle, Kotlin folders, Kotlin package declarations,
      manifest, `OWN_PACKAGE`, `app_platform.dart` and launcher own-package filter.
- [ ] `CHANNEL_NAME` is identical in Dart and Kotlin.
- [ ] `LAUNCHER_KIT_SOURCE_TAG.txt` and `LAUNCHER_TEMPLATE_VERSION.txt` exist.
- [ ] `.launcher-kit-proposed` files were reviewed and merged.
- [ ] Firebase files are regenerated for the new package.
- [ ] AdMob IDs are the target app's own IDs in Firestore, not demo IDs.
- [ ] Firestore rules include all five config collections plus `app_events`.
- [ ] `flutter pub get` and `flutter analyze` succeed.
- [ ] On-device: gate first; HOME grant unlocks without flashing; Home presses
      stay on launcher; removing HOME restores gate.
- [ ] On-device: onboarding pages show, overview ads respect the v5.1.1 doc.
- [ ] On-device: resume ad chain works and failover reaches next format.
- [ ] On-device: overlay prompt appears only after HOME grant and delay.
- [ ] `app_events` receives semantic events; no raw x/y pointer events.

Useful scans:

```
grep -rE '__[A-Z0-9_]+__' lib android tool firestore || true
grep -rE 'app\.[a-z0-9_-]+\.[a-z0-9_-]+|adfarm-v2-|vd-launcher-[0-9]|1:[0-9]{12}:android:' lib android tool firestore || true
grep -rE 'ca-app-pub-[0-9]+[~/{]' lib android tool firestore || true
flutter pub get
flutter analyze
```

The first two scans should be empty. The third lists every numeric ad ID in the
target. Google test IDs are expected for a clean export; production builds must
use the target app's own IDs only.

---

## 9. Hard rules

- Do not add reviewer detection or review-time behaviour changes.
- Do not put secrets in Firestore plaintext config.
- Do not reuse demo ad IDs in production.
- Do not restore task clearing after HOME grant.
- Keep `runApp()` before slow service initialization.
- Keep the gate locked until the HOME role is confirmed.
- Do not draw ads over other applications; the overlay is only a tappable
  shortcut owned by this app.
- Do not change versions or republish releases as part of kit application.
- Keep the kit folder in the target as the provenance record.
