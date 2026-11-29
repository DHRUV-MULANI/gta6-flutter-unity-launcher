# Firestore schema used by the launcher

Current project in this workspace: `vd-launcher-2026-11-13`, database id
`default` (not the literal `(default)`). A derived app should use its own
project and/or its own app entry.

## Collections and documents

| Path | Read by app? | Purpose |
| --- | --- | --- |
| `adfarm_override/live_config` | Yes, first | Authoritative plaintext config. All 33 fields editable in the console. `ads_enabled` is a real top-level boolean. |
| `adfarm_config/v2_1_live_encrypted` | Yes, fallback | Encrypted `p` baseline plus top-level `ads_enabled` fallback. |
| `ad_config/main_v2` | Yes, fallback | Older encrypted mirror. |
| `adfarm_config/v1_plaintext_fallback` | Yes, fallback | Older plaintext fallback. |
| `ad_config/main` | Yes, fallback | Original v1 plaintext document. |
| `adfarm_manifest/index` | No | Documentation catalog. Lists active document and fallback order. |
| `adfarm_manifest/<document>` | No | Per-document metadata. |
| `adfarm_examples/*` | No | Copy-paste pool/chain examples. |

## Rules

Current deployed rules include:

```
match /adfarm_override/{docId} {
  allow read: if true;
  allow write: if false;
}
```

Other config collections are public-read and write-protected as well. Client
apps must not be able to write config.

## Config body highlights

The source `firestore/ad_config_v2.json` contains:
- `ads_enabled` and individual ad-family switches.
- Cooldowns and gaps: `app_open_cooldown_seconds`,
  `interstitial_cooldown_minutes`, `fullscreen_min_gap_minutes`,
  `aggressive_min_gap_seconds`, `aggressive_ad_timeout_seconds`.
- Session limits such as `interstitial_max_per_session`.
- Launcher settings: `launcher_home_favorites_limit`, `launcher_drawer_columns`.
- `ad_units`: pools/arrays per format, not single strings.
- `placements`: 42 slots with `enabled`, `format`, `ad_unit`, `position`.
- Aggressive ad chains for launch/home flows.

## Merge behaviour

- Override document is read first.
- Each console field replaces the decrypted baseline field.
- `ad_units` and `placements` are merged as maps, not replaced wholesale.
- A missing field keeps the existing baseline value.

## Seeding a derived app

1. Copy `firestore/ad_config_v2.json` into the template app.
2. Replace ad unit placeholders with your own IDs.
3. Generate new encryption constants.
4. Run `python3 tool/seed_firestore.py` against the new project.
5. Deploy `firestore.rules`.
6. Create `adfarm_override/live_config` with the console-editable plaintext
   fields. Keep `ads_enabled` false during Play review if ads are not ready.

## Console editing rules

- Edit `adfarm_override/live_config` for live changes.
- Do not hand-edit `p`; the GCM tag will fail.
- `adfarm_manifest/*` is documentation only; the app never reads it.
- After changing key material, reseed the encrypted fallback and rebuild.
