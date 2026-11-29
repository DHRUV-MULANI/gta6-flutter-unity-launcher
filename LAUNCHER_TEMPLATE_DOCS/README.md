# AD_FARM launcher template docs

This folder is a standalone documentation set for reusing the v4.1.1 and v5.1.1
launcher stacks in other Android/Flutter apps. It does not change the app or
the shipping release.

Start here:

| File | What it answers |
| --- | --- |
| `01-LAUNCHER-ARCHITECTURE.md` | What code makes the launcher and HOME gate work, file by file. |
| `02-REUSE-OPTIONS.md` | All four reuse options, with benefits, disadvantages, effort and steps. |
| `03-TEMPLATE-SETUP.md` | Recommended route: build a sanitised template repo and spin up new apps. |
| `04-ENCRYPTION.md` | What the AES-256-GCM config encryption is, what it protects, and how to rotate keys. |
| `05-FIRESTORE-SCHEMA.md` | Which Firestore docs are read, which are documentation, and which are console-editable. |
| `06-VERIFICATION-CHECKLIST.md` | On-device checks before shipping a derived launcher app. |
| `07-PLAY-POLICY.md` | Store-listing and permission rules for apps that request the HOME role. |
| `08-TROUBLESHOOTING.md` | Known failure modes: blank startup, flash back to OEM home, role loss, identity swap. |
| `MIGRATION/NEW_APP_MIGRATION.md` | Complete package/Firestore/keys/encryption migration guide when moving the launcher into a new app. |
| `../LAUNCHER_KIT_V4_1_1/` | Final v4.1.1 copy-paste kit: `dropin/`, `merge/`, apply script, source tag and AI instructions. |
| `../LAUNCHER_KIT_V5_1_1/` | Clean v5.1.1 export: HOME gate, all ad triggers, overview ads, analytics, overlay, runtime AdMob ID, neutral theme, blank/test ads and source-difference docs. |
| `templates/config.env.example` | Placeholder list for a new derived app. |
| `templates/placeholders.txt` | Every placeholder that must be replaced, and where. |
| `templates/new_launcher.sh.example` | Skeleton setup script for the template route. |
| `CHANGELOG.md` | Baseline and document history. |

## One-line summary

There is no single "launcher doc" in the app repo. The launcher is a stack:
`lib/platform/home_role_gate.dart` + `lib/screens/launcher_screen.dart` +
`MainActivity.kt` / `LauncherActivity.kt` + the manifest aliases, backed by
Firestore config and optional AES-256-GCM fallback encryption.

## Recommended route

For one other app: copy the source (option 1).
For several apps: build the template repo (option 2), then consider the reusable
package (option 3) once the pattern is stable.

Do not decompile the release APK to recover the launcher. The source is already
in `AD_FARM_V4`; source-based reuse is safer and reproducible.
