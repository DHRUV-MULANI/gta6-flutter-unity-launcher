# Reuse options: benefits, disadvantages, and how

There are four practical source-based options. A fifth idea, decompiling the
release APK, is listed at the end and is not recommended.

## Option 1 — Copy the source into the other app

Best for: one additional app, or a quick proof of concept.

Benefits
- Fastest. No refactor or API design needed.
- Full control over every file in the derived app.
- Easy to verify with `flutter analyze` and an immediate device run.
- No dependency on a template repo staying in sync.

Disadvantages
- Every bug fix must be copied manually to every app.
- Easy to miss one of the identity constants (channel string, namespace, alias
  names, `OWN_PACKAGE`, Firebase files).
- Divergence grows quickly; after three apps it becomes painful.
- No single place to document the permission flow.

How
1. Copy the files listed in `01-LAUNCHER-ARCHITECTURE.md` into the target app.
2. Replace every placeholder from `templates/placeholders.txt`.
3. Regenerate Firebase wiring for the new package/project.
4. Use your own AdMob app ID and unit IDs.
5. Seed Firestore with the plaintext override plus encrypted fallback.
6. Run the checklist in `06-VERIFICATION-CHECKLIST.md`.

Effort: low now, high later.

## Option 2 — Sanitised template repo (recommended)

Best for: two or more derived launcher apps.

Benefits
- One canonical source and one canonical doc set.
- Placeholders make required changes explicit.
- Setup script automates package rename, Firebase generation and first build.
- Per-app encryption keys can be generated instead of reused.
- New apps start from a known-good v4.1.1 baseline.

Disadvantages
- Need to maintain the template and the setup script.
- `flutterfire configure` can be interactive; the script needs a check step.
- Custom UI changes per app can drift back into the template by accident.

How
1. Create a private repo `launcher_template` from a sanitised copy of
   `AD_FARM_V4` (no release APKs, no `play_assets`, no `local.properties`, no
   Terms HTML).
2. Replace app-specific values with placeholders from
   `templates/placeholders.txt`.
3. Add `scripts/new_launcher.sh` based on
   `templates/new_launcher.sh.example`.
4. Add per-app encryption key generation: passphrase, salt and `keyId` are
   written into both `lib/config/ad_crypto.dart` and `tool/seed_firestore.py`.
5. Add a `bootstrap` command that seeds Firestore and deploys `firestore.rules`.
6. Keep a `TEMPLATE_VERSION` file and record it in each generated app.

Effort: medium once, low per app.

## Option 3 — Reusable Flutter package + Android module

Best for: many apps, or a team maintaining launcher features centrally.

Benefits
- Single source of truth for the gate, UI and channel contract.
- Bug fixes land in all apps by upgrading a dependency.
- Cleaner separation: app code wires Firebase, ads and branding.
- Easier to unit-test the role state machine.

Disadvantages
- Most engineering work upfront.
- Android library modules and manifest merging are fiddly, especially with
  activity aliases and two Flutter activities.
- Exposing a customisable launcher UI without leaking internals takes design.
- Debugging channel/version mismatches across app and package.

How
1. Create Dart package `launcher_core` exporting `HomeRoleGate`,
   `AppPlatform`, `LauncherScreen` and config models.
2. Move the method-channel implementation into an Android library module or
   base activities that apps extend.
3. Define a stable channel contract and version it.
4. Each app keeps its own manifest aliases, Firebase config, AdMob IDs and
   Firestore keys.
5. Apps depend on the package via `path:` during development, then git/private
   pub host.

Effort: high once, lowest per app thereafter.

## Option 4 — Launcher mode inside one app

Best for: one codebase that can be enabled per build/firebase config.

Benefits
- One repo and one build pipeline.
- Easy staged rollout with a config flag.
- Shared downloader and launcher code stays together.

Disadvantages
- Every APK still needs its own package ID and Play listing.
- Play listing must describe launcher behaviour honestly if the mode is on.
- Config flags can blur which build has which permission flow; needs discipline.
- Not a real "template" for unrelated apps.

How
1. Add a `launcher_mode` flag in config (Firestore or build flavor).
2. Route to `LauncherScreen` when enabled.
3. Keep the HOME role request user-initiated and visible.
4. Document which builds are launcher builds and which are not.

Effort: medium, only worthwhile if all derived apps share one codebase.

## Not recommended: decompile the APK

You already have the source in `AD_FARM_V4`. APK decompilation loses comments,
structure and build context, and can produce broken generated code. Use source.

## Decision guide

| Situation | Pick |
| --- | --- |
| One other app, need it now | Option 1 |
| Several apps, same launcher baseline | Option 2 |
| Many apps, long-term maintenance | Option 3 |
| One codebase, multiple flavors | Option 4 |
