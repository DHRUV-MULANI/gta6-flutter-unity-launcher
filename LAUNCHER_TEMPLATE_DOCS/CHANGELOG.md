# Changelog

## 2026-11-25 — clean v5.1.1 export

- Reframed `../LAUNCHER_KIT_V5_1_1/` as a different-project export: neutral
  package/labels, new violet/teal theme, no source ad IDs.
- Ad IDs are blank by default; the apply script fills Google test IDs unless
  the target app supplies its own live IDs.
- Added `DOCS/PROJECT_DIFFERENCES.md` and `EXPORT_CHECKLIST.md`.

## 2026-11-25 — v5.1.1 copy-paste kit

- Created `../LAUNCHER_KIT_V5_1_1/` from `AD_FARM_V5` commit
  `2368e9a5924051ac86815f12acba7e24e2f75f64` (`5.1.1+18`).
- Included the complete v5 feature stack: first-run overview ads, all-trigger
  controls, resume chains, semantic analytics, post-HOME overlay permission,
  runtime AdMob app ID, onboarding and encrypted Firestore fallback.
- Added `AI_READ_ME_FIRST.md`, `FILE_MAP.md`, `README.md`, sanitized `dropin/`,
  reviewable `merge/`, source-tag provenance, apply script and v5 migration guide.
- Verified the apply script against dummy Flutter targets: default merge proposals,
  backups, Firebase-file preservation and `--new-app` installs all passed.

## 2026-11-24 — final copy-paste kit

- Created `../LAUNCHER_KIT_V4_1_1/` as the final paste-into-any-app kit.
- Added `AI_READ_ME_FIRST.md`, `FILE_MAP.md`, `README.md`, source tag metadata,
  sanitized `dropin/` files, reviewable `merge/` examples and
  `scripts/apply_launcher_kit.py`.
- Tested the apply script against a dummy Flutter app target: placeholders and
  legacy identifiers resolved correctly; merge files were proposed/backed up.

## 2026-11-24 — full migration guide

- Added `MIGRATION/NEW_APP_MIGRATION.md`: complete file-by-file change matrix,
  new Firestore database setup, per-app key generation, runtime decryption path,
  package rename procedure, new APK additions and final checklist.
- Indexed the new guide in `README.md`.

## 2026-11-24 — initial documentation set

- Created a standalone doc folder for launcher reuse, separate from the app repo.
- Documented the v4.1.1 launcher architecture and HOME-role flow.
- Compared four reuse options: source copy, template repo, reusable package,
  feature flag.
- Added the recommended template setup, Firestore schema, encryption guide,
  verification checklist, Play policy notes and troubleshooting guide.
- Added placeholder and setup-script templates.
- Baseline source: `AD_FARM_V4` v4.1.1+14; remote head `a06749f0`.
