# WHERE_TO_ADD_AD_IDS — the exact places an AdMob unit id can go

One page, no scrolling through the schema. There are exactly **two** places in
the configuration that accept an ad unit id, and both accept either one id or a
list of ids (a pool).

| # | Where | Field | One id or a pool | Wins over |
| --- | --- | --- | --- | --- |
| 1 | A single slot | `placements.<slot>.ad_unit` | yes | the format pool |
| 2 | A whole format | `ad_units.<format>` | yes | `--dart-define` / demo unit |

Everything is inside the **live encrypted document**, so you do not type these
in the Firestore console. You edit the seed file and reseed:

```
firestore/ad_config_v2.json          ← edit here
        │
        ▼
python3 tool/seed_firestore.py       ← writes the whole named bundle
        │
        ▼
adfarm_config/v2_1_live_encrypted    ← the app reads this (one field: p)
```

The app picks up the new values through its Firestore snapshot listener, so a
reseed is enough — no rebuild, no reinstall.

---

## 1. Per-format id — change it for every slot of that format

```json
"ad_units": {
  "app_open":             "ca-app-pub-0000000000000000/0000000000",
  "banner_adaptive":      ["ca-app-pub-0000000000000000/0000000001",
                            "ca-app-pub-0000000000000000/0000000002"],
  "banner_inline":        "ca-app-pub-0000000000000000/0000000003",
  "banner_fixed":         "ca-app-pub-0000000000000000/0000000004",
  "interstitial":         "ca-app-pub-0000000000000000/0000000005",
  "rewarded":             "ca-app-pub-0000000000000000/0000000006",
  "rewarded_interstitial":"ca-app-pub-0000000000000000/0000000007",
  "native":               "ca-app-pub-0000000000000000/0000000008",
  "native_video":         "ca-app-pub-0000000000000000/0000000009",
  "picture_in_picture":   "ca-app-pub-0000000000000000/0000000010"
}
```

There are ten keys. `ca-app-pub-0000000000000000/…` is a placeholder — replace
each value with a real unit from AdMob → Apps → Ad units.

A list means: one unit per session (sticky, rotated per install), and the next
entry is used when one fails inside a load. The matching demo defaults are in
`FIREBASE_PARAMETERS.md` § 3.3.

## 2. Per-slot id — override one placement only

```json
"placements": {
  "home.banner": {
    "enabled": true,
    "format": "banner_adaptive",
    "ad_unit": ["ca-app-pub-0000000000000000/0000000101",
                "ca-app-pub-0000000000000000/0000000102"],
    "position": "inline"
  },
  "launcher.drawer.native": {
    "enabled": true,
    "format": "native",
    "ad_unit": "ca-app-pub-0000000000000000/0000000103",
    "position": "bottom"
  }
}
```

`ad_unit: ""` (or leaving it out) means "use `ad_units.<format>`". A slot pool
is tried **before** the format pool and does not replace it: when every slot
unit fails, the load continues with the format pool, then the `--dart-define`
unit, then the baked-in demo unit.

The full slot list (42 placements) is in `FIREBASE_PARAMETERS.md` § 3.4, and
`INDEX.md` points at the file map.

## 3. Full-screen trigger override — read this before using it

Two placements replace *two* formats each:

| Placement | Replaces |
| --- | --- |
| `aggressive.app_launch.ad_unit` | `ad_units.app_open` **and** `ad_units.interstitial` |
| `aggressive.home_reward.ad_unit` | `ad_units.rewarded` **and** `ad_units.rewarded_interstitial` |

Leave both empty (the default) to give each format its own id. Setting one of
them forces the same id on both formats of that chain.

## 4. What happens when an id fails

- **Inside one load:** the failed unit is skipped immediately, and the request
  moves to the next pool entry (then the next tier). No waiting.
- **Next request:** the pool starts again from the session pick. The failed
  unit is **not** benched — it gets another try, and if it fails again that
  load moves on.
- **Caps:** widgets try at most 3 candidates per slot per load; the full-screen
  controller retries at most 3 times per format per load.
- **Diagnostics:** `AdUnits.failureCounts` counts failures per unit for the
  session; it never changes the pick order.

Logcat proof of the decision:

```
Ad interstitial attempt 0 -> ca-app-pub-…/0000000099
Ad interstitial failed on ca-app-pub-…/0000000099; trying the next pool unit
Ad interstitial attempt 1 -> ca-app-pub-…/1033173712
Ad interstitial loaded from ca-app-pub-…/1033173712
```

## 5. Hard rules

1. Ids must match `^ca-app-pub-[0-9]{16}/[0-9]{10}$`. Anything else is dropped
   silently, which looks like "the pool is empty".
2. Do not put an **app id** (`ca-app-pub-…~…`, tilde) in `ad_units`. That value
   goes in `android/app/src/main/AndroidManifest.xml` /
   `build.gradle.kts` only.
3. Edit `firestore/ad_config_v2.json`, not the encrypted document.
4. Console-only edits are only safe on
   `adfarm_config/v1_plaintext_fallback`, and that document is only read when
   every higher-priority document is missing. Deleting the live document to
   "activate" a plaintext edit takes the ads down to plaintext for every
   install — don't do that casually.
5. After a reseed, verify with:

```bash
python3 tool/seed_firestore.py --get | head -40     # decrypted config
adb logcat -s flutter:* | grep "Ad "                # picks and loads
```

See `README.md` § 3.5 (pools + failover), `FIREBASE_PARAMETERS.md` § 4.2
(edit + reseed) and `artifacts/README.md` (which APK carries this behaviour).
