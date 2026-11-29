# Clean export checklist

Use this before handing the kit to another app.

1. Copy `config.env.example` to `config.env`.
2. Set identity values only:
   APP_NAME, APP_LABEL_LOCKED, APP_LABEL_UNLOCKED, PACKAGE_ID,
   KOTLIN_PACKAGE, CHANNEL_NAME, FIREBASE_PROJECT,
   FIREBASE_PROJECT_NUMBER, FIREBASE_ANDROID_APP_ID.
3. Leave all AD_* values blank for Google test ads, or fill the target app's
   own live IDs. Never paste IDs from another project.
4. Generate fresh encryption values:
   openssl rand -hex 32
   openssl rand -hex 16
5. Run the apply script from the target app root.
6. Regenerate Firebase files; do not copy Firebase files from anywhere.
7. Seed a new Firestore database with the target app's own config and keys.
8. Replace branded binary assets and launcher icons.

Scans after apply:

    grep -rE '__[A-Z0-9_]+__' lib android tool firestore || true
    grep -rE 'app\.[a-z0-9_-]+\.[a-z0-9_-]+|adfarm-v2-|vd-launcher-[0-9]|1:[0-9]{12}:android:' lib android tool firestore || true
    grep -rE 'ca-app-pub-[0-9]+[~/{]' lib android tool firestore || true

The first two scans should be empty. The third should show only Google test IDs
or the target app's own IDs.

Expected clean export files:

    dropin/                    launcher-owned architecture
    merge/                     host-app-owned examples
    DOCS/PROJECT_DIFFERENCES.md what changed versus the source app
    DOCS/NEW_APP_MIGRATION.md   full setup guide
    SOURCE_TAG.txt             provenance only
    TEMPLATE_VERSION           5.1.1
    config.env.example         blank ads, neutral labels
    scripts/apply_launcher_kit.py
