# Template setup (recommended option 2)

Target layout for a new private repo, for example `launcher_template`:

```
launcher_template/
  TEMPLATE_VERSION
  README.md
  scripts/new_launcher.sh
  templates/config.env.example
  app/                      <- sanitised AD_FARM_V4 source
  docs/                     <- copy of this LAUNCHER_TEMPLATE_DOCS set
```

## 1. Sanitise the source

Remove before putting source into the template:
- `build/`, `.dart_tool/`, `*.apk`, `*.zip`
- `play_assets/`, `ss.zip`
- `android/local.properties`
- `.prowl/`, `.prowl-setup.lock`
- `terms_of_service.html` (hosted terms stay external)
- release-specific keys or service accounts

Keep:
- `lib/`, `android/app/src/`, `firestore/`, `tool/`, assets, rules, pubspec,
  README/INDEX/FIREBASE_PARAMETERS docs.

## 2. Placeholders

Use `templates/placeholders.txt`. The critical code-level ones are:

| Placeholder | Appears in |
| --- | --- |
| `__PACKAGE_ID__` | `pubspec.yaml`? no; Android `applicationId`, namespace, manifest, Kotlin package, `OWN_PACKAGE` |
| `__CHANNEL_NAME__` | `lib/platform/app_platform.dart`, `MainActivity.kt` |
| `__APP_NAME__` | strings, AndroidManifest alias labels, docs |
| `__FIREBASE_PROJECT__` | `lib/firebase_options.dart`, `firebase.json`, docs |
| `__ADMOB_APP_ID__` | AndroidManifest meta-data, build config |
| `__AD_UNIT_*__` | `firestore/ad_config_v2.json` |
| `__KEY_ID__` | `lib/config/ad_crypto.dart`, `tool/seed_firestore.py`, manifest docs |

Do not leave the old method channel `app.herohondas.baby/platform` in a derived app.

## 3. Script outline

See `templates/new_launcher.sh.example`. It must:
1. Clone the template.
2. Read `templates/config.env.example` copied to `config.env`.
3. Replace placeholders across source with `sed`/Python.
4. Rename Kotlin package directories to match the new namespace.
5. Run `flutterfire configure --project=... --android-package-name=...` or copy
   generated `firebase_options.dart` and `google-services.json`.
6. Generate new encryption constants and write them to both Dart and Python.
7. Run `flutter pub get` and `flutter analyze`.
8. Seed Firestore with the new project/database.
9. Build the APK and print the checklist path.

The script should stop on any error and should never silently reuse demo ad IDs.

## 4. Per-app encryption setup

1. Generate a new passphrase, salt and `keyId` for the derived app.
2. Update `lib/config/ad_crypto.dart`:
   - `keyId`, `iterations`, `_passphrase`, `_salt`.
3. Update `tool/seed_firestore.py`:
   - `ENC_ALGORITHM`, `ENC_KEY_ID`, `ENC_PASSPHRASE`, `ENC_SALT`,
     `ENC_ITERATIONS`.
4. Check the round trip:
   - `python3 tool/seed_firestore.py --get`
   - `dart tool/verify_v2_crypto.dart` with a freshly generated payload.
5. Seed both the plaintext override and the encrypted fallback.
6. Deploy `firestore.rules`.

Dart and Python constants must match exactly, including iterations and salt.
See `04-ENCRYPTION.md`.

## 5. Firebase and ads

- Create a new Firebase project or use a separate app in the existing project
  with the new package ID.
- Download a fresh `google-services.json`.
- Generate `lib/firebase_options.dart` with `flutterfire configure`.
- Firestore database is named `default` in the current setup; create the same
  named database in the new project if you reuse the tooling.
- Use your own AdMob app ID and live unit IDs. Demo IDs are only for local tests.

## 6. First build and verification

```
flutter pub get
flutter analyze
./build_v4_release.sh /tmp/<app>_symbols
```

Then run `06-VERIFICATION-CHECKLIST.md` on a real device. Do not publish until
gate, role grant, Home press, role removal and identity swap all pass.

## 7. Template maintenance

- Keep `TEMPLATE_VERSION` in the template and copy it into generated apps.
- When a fix is made (for example the v4.1.1 flash fix), bump the version and
  write a note in `CHANGELOG.md`.
- Generated apps should record the template version in their own release notes.
