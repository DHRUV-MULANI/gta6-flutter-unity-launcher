# LAUNCHER_KIT_V5_1_1 — clean export

Copy-paste launcher/feature kit for v5.1.1 (`5.1.1+18`, source commit
`2368e9a5924051ac86815f12acba7e24e2f75f64`).

This is a different project export. It copies the launcher architecture and
behavior, not the source app's identity:

    new neutral package/channel/labels
    new violet/teal theme
    blank ad IDs -> Google test ads by default
    no source ad IDs, keys, Firebase project or package
    new Firestore project and keys to be supplied by the target app

Paste this whole folder into the root of another Flutter Android app, then tell
the AI:

> Read LAUNCHER_KIT_V5_1_1/AI_READ_ME_FIRST.md and apply the v5 launcher to this app.

The AI fills `config.env`, runs `scripts/apply_launcher_kit.py`, and follows
`FILE_MAP.md`. Start with `DOCS/PROJECT_DIFFERENCES.md` and
`EXPORT_CHECKLIST.md`.

Source provenance is written into the target app as
`LAUNCHER_KIT_SOURCE_TAG.txt`; version is written as
`LAUNCHER_TEMPLATE_VERSION.txt`.

Do not edit files inside `dropin/` unless changing the launcher itself.
`merge/` files are examples for host-app-owned files and must be reviewed.
Firebase files and `GeneratedPluginRegistrant.java` are never copied over.
