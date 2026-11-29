# FIREBASE_PARAMETERS — AD_FARM V3.0 (encrypted Firestore config)

Recovery sheet for the Firebase project that controls the **v2.1** ad-farm
build. If an edit breaks the launcher, the ads, the theme, or the shortcuts,
restore the values below.

- **Firebase project id:** `__FIREBASE_PROJECT__`
- **Android app id:** `__FIREBASE_ANDROID_APP_ID__`
- **Package name:** `__PACKAGE_ID__`
- **Private repo:** `https://github.com/DHRUV-MULANI/the_destiniy_adfarm`
  (release `v3.0.0-adfarm` carries the v3.0.0 APK as an asset)
- **Config source (primary):** Firestore document
  **`adfarm_config/v2_1_live_encrypted`** in the **named** Firestore Native
  database `default` (region `asia-south1`, standard edition). This is *not*
  the magic `(default)` database — the app and `firebase.json` both select
  `database: "default"` explicitly.
- **Document shape:** one opaque field `p`; the whole configuration and all
  envelope metadata are inside one AES-256-GCM ciphertext.
- **Fallback order:** `adfarm_config/v2_1_live_encrypted` →
  `ad_config/main_v2` (encrypted mirror) →
  `adfarm_config/v1_plaintext_fallback` → `ad_config/main` (v1).
- **Config source (last fallback):** Remote Config template
  `remoteconfig.template.json` (37 parameters).
- **Seed file:** `firestore/ad_config_v2.json` (plaintext source of truth)
- **Seeding / inspection tool:** `tool/seed_firestore.py`
- **Crypto implementation:** `lib/config/ad_crypto.dart` (Dart) and
  `tool/seed_firestore.py` (Python) — **must stay identical**
- **Bundled defaults:** `lib/config/remote_app_config.dart`

### Named Firestore layout

| Collection | Document | Contents |
| --- | --- | --- |
| `adfarm_config` | `v2_1_live_encrypted` | **Live config.** Single `p` ciphertext. |
| `adfarm_config` | `v2_0_legacy_encrypted` | v2.0 envelope (metadata + `enc_payload`), reference/rollback. |
| `adfarm_config` | `v1_plaintext_fallback` | Plaintext copy you can edit in the console. |
| `adfarm_manifest` | `index` | Plaintext catalog: active doc, fallback order, counts, chips. |
| `adfarm_manifest` | `v2_1_live_encrypted`, `v2_0_legacy_encrypted`, `v1_plaintext_fallback`, `main_v2`, `main` | One metadata doc per config document. |
| `adfarm_examples` | `ad_unit_pools`, `fullscreen_chains` | Copy-paste examples for the v2.1 controls. |
| `ad_config` | `main_v2` | Encrypted compatibility mirror for older APKs. |
| `ad_config` | `main` | Original v1 plaintext document. |

Firestore is not a secret store. The ciphertext is obfuscation, not a security
boundary — the passphrase ships in the APK. Never put API keys, tokens, or
credentials in the document.

---

## 1. Encryption envelope

### 1.1 Constants (must match in Dart and Python)

| Constant | Value | Where |
| --- | --- | --- |
| Algorithm | `AES-256-GCM` | `AdCrypto.algorithmName` / `ENC_ALGORITHM` |
| Key id | `__KEY_ID__` | `AdCrypto.keyId` / `ENC_KEY_ID` |
| KDF | PBKDF2-HMAC-SHA256 | both |
| Iterations | `120000` | `AdCrypto.iterations` / `ENC_ITERATIONS` |
| Key length | 32 bytes (256-bit) | both |
| Salt | `__SALT__` | both |
| Passphrase | `__PASSPHRASE__` | both |
| Nonce | 12 random bytes per write | both |
| Tag | 16 bytes (GCM default) | both |
| Payload | `base64(nonce ‖ ciphertext ‖ tag)` | both |

Changing **any** of these on one side only makes every installed app fail to
decrypt and fall back to plaintext `main`. Change both and reseed together.

### 1.2 Envelope document (`adfarm_config/v2_1_live_encrypted`)

| Field | Type | Example | Purpose |
| --- | --- | --- | --- |
| `p` | string | `sQQcABXJ+7ec…` (~9.6 kB base64) | The full envelope + config, encrypted. |

A public unauthenticated read returns exactly one field, `p`. It must **never**
contain `ad_units`, `placements`, `key_id`, `updated_at`, or any other plaintext
metadata — v2.1 moved even the envelope metadata inside the ciphertext.

The legacy v2.0 layout (`adfarm_config/v2_0_legacy_encrypted`) keeps 7 readable
fields for reference only:

| Field | Type | Example | Purpose |
| --- | --- | --- | --- |
| `version` | int | `2` | Schema version. |
| `schema` | string | `ad_config.v2` | Human-readable schema tag. |
| `updated_at` | string | `2026-11-14T06:49:12Z` | UTC write time. |
| `enc_algo` | string | `AES-256-GCM` | Algorithm tag. |
| `key_id` | string | `__KEY_ID__` | Which key encrypted this payload. |
| `enc_iterations` | int | `120000` | PBKDF2 rounds used. |
| `enc_payload` | string | `sQQcABXJ+7ec…` | The full config, encrypted. |

### 1.3 What the app does with it

1. Listener fires on `adfarm_config/v2_1_live_encrypted`.
2. `_applyFirestoreData` reads `p`, calls `AdCrypto.decryptPayload`.
3. PBKDF2 derives the key (cached in memory for the process), AES-GCM decrypts,
   JSON parses to an envelope; the app applies `envelope.config` (or the map
   itself for older payloads).
4. `_applyFirestore(clear, encrypted: true, keyId: …)` validates and applies it.
5. Failure to decrypt is logged and the app keeps the current configuration (a
   compact document has no plaintext fields to fall through to).

---

## 2. How the app reads configuration

1. **Startup.** `RemoteAppConfig.initialize()` opens a live snapshot listener on
   the first source that exists, in this order:
   `adfarm_config/v2_1_live_encrypted` → `ad_config/main_v2` →
   `adfarm_config/v1_plaintext_fallback` → `ad_config/main`. The first snapshot
   is decrypted and applied during startup; later snapshots are applied while
   the app runs — **reseeding reaches a running device in seconds, with no
   fetch interval and no restart**.
2. **v1 fallback.** If every encrypted document is gone, the listener lands on
   `adfarm_config/v1_plaintext_fallback` (or the original `ad_config/main`) and
   applies it directly.
3. **Remote Config fallback.** If no document is reachable, the app activates
   the Remote Config template (5-minute interval in debug, 12-hour in release).
   When Firestore recovers, the next snapshot re-applies it.
4. **Last resort.** Bundled defaults in `lib/config/remote_app_config.dart`
   (aggressive defaults are `true`).
5. **Validation.** Values are validated in `_applyFirestore()` /
   `_readValues()` (clamps, allowed choices, safe HTTPS URLs, colour parsing,
   ad-unit shape). Invalid values fall back to the previous/default value.
   Unknown placement keys are ignored.
6. **Manual refresh.** **Settings → Refresh Firestore configuration** calls
   `refresh()` — a direct server read of each source in order, then Remote
   Config. The subtitle shows the live source:
   `Firestore v2 (AES-256-GCM)`, `Firestore (plaintext)`, or
   `Remote Config fallback`, plus the last fetch time.

Success log lines:

```
I/flutter: Firestore config source: adfarm_config/v2_1_live_encrypted
I/flutter: Firestore ad_config applied: 42 placements, 10 ad units (AES-256-GCM, key_id=__KEY_ID__).
```

Plaintext-fallback log line:

```
I/flutter: Firestore ad_config applied: 42 placements, 10 ad units (plaintext).
```

---

## 3. Config schema (inside the ciphertext)

32 top-level fields. Missing fields keep the current value, but a reseed always
replaces the whole payload, so treat `firestore/ad_config_v2.json` as
all-or-nothing.

### 3.1 Aggressive ad settings (the ad-farm controls)

| Field | Type | Default | Allowed / clamp | Purpose |
| --- | --- | --- | --- | --- |
| `aggressive_ads_enabled` | bool | `true` | `true` / `false` | Master switch for every aggressive trigger. |
| `aggressive_launch_ad_enabled` | bool | `true` | `true` / `false` | Full-screen ad before an app launches from the launcher. |
| `aggressive_home_reward_enabled` | bool | `true` | `true` / `false` | Rewarded ad when the launcher returns to the foreground. |
| `aggressive_launcher_start_ad_enabled` | bool | `true` | `true` / `false` | Ad when the launcher cold-starts. |
| `aggressive_launch_format` | string | `alternate` | `interstitial`, `app_open`, `alternate` | Legacy launch-ad preference; used to order the chain. |
| `aggressive_home_format` | string | `rewarded` | `rewarded`, `rewarded_interstitial`, `alternate` | Legacy Home-ad preference; used to order the chain. |
| `aggressive_launch_chain` | array | `[app_open, interstitial, rewarded, rewarded_interstitial]` | any of those four formats | **v2.1** ordered failover chain for an app launch. |
| `aggressive_home_chain` | array | `[rewarded, rewarded_interstitial, interstitial, app_open]` | any of those four formats | **v2.1** ordered failover chain for a Home return. |
| `aggressive_min_gap_seconds` | int | `2` | `0`–`60` | Min time between a recorded ad and the next Home reward. |
| `aggressive_ad_timeout_seconds` | int | `180` | `30`–`600` | Wait before a stuck full-screen ad is abandoned. |

The per-placement `format` in `placements.aggressive.app_launch` /
`placements.aggressive.home_reward` / `placements.launcher.start` overrides the
order of the chain for that trigger. `alternate` swaps the first two formats on
every other trigger.

### 3.2 Global ad settings

| Field | Type | Default | Allowed / clamp | Purpose |
| --- | --- | --- | --- | --- |
| `ads_enabled` | bool | `true` | `true` / `false` | Global kill switch; `false` makes every `AdUnits.*Id()` return null. |
| `app_open_enabled` | bool | `true` | `true` / `false` | Normal App Open manager (separate from the aggressive controller). |
| `interstitials_enabled` | bool | `true` | `true` / `false` | Normal interstitial manager. |
| `app_open_cooldown_seconds` | int | `30` | `30`–`86400` | Normal App Open cooldown. |
| `interstitial_cooldown_minutes` | int | `15` | `15`–`1440` | Normal interstitial cooldown. |
| `interstitial_max_per_session` | int | `2` | `0`–`2` | Normal interstitials per session. |

### 3.3 Ad units — `ad_units` map (10 keys)

| Key | Default (Google demo) | Purpose |
| --- | --- | --- |
| `app_open` | `__AD_UNIT_APP_OPEN__` | App Open unit. |
| `banner_adaptive` | `__AD_UNIT_BANNER_ADAPTIVE__` | Anchored adaptive banner. |
| `banner_inline` | `__AD_UNIT_BANNER_ADAPTIVE__` | Inline adaptive banner. |
| `banner_fixed` | `__AD_UNIT_BANNER__` | Fixed 320×50 banner. |
| `interstitial` | `__AD_UNIT_INTERSTITIAL__` | Interstitial. |
| `rewarded` | `__AD_UNIT_REWARDED__` | Rewarded. |
| `rewarded_interstitial` | `__AD_UNIT_REWARDED_INTERSTITIAL__` | Rewarded interstitial. |
| `native` | `__AD_UNIT_NATIVE__` | Native. |
| `native_video` | `__AD_UNIT_NATIVE_VIDEO__` | Native video. |
| `picture_in_picture` | `__AD_UNIT_PICTURE_IN_PICTURE__` | Stored for a future native implementation; the Flutter plugin cannot render it. |

AdMob application id (not a unit): `__ADMOB_APP_ID__`.

**Each value may be a string or an ordered list (a pool).** v2.1 selects one
unit per app session (sticky), rotates the starting unit per install, and fails
over down the list when a load fails.

A failed unit is **not** benched (v3.0.0 removed the old 10-minute cooldown):

- the failure only skips that unit for the rest of the load that failed, so the
  request immediately moves to the next pool entry;
- the next fresh request starts again from the same session pick, so the unit
  that failed gets another chance — if it fails again, that load moves on;
- past the end of the pool the attempt index wraps, so a one-entry pool behaves
  like a single unit and a two-entry pool alternates instead of giving up;
- the controller retries at most three times per format per load; widgets try
  at most three candidates per slot per load.

Selection is `AdUnits.pick(format, attempt)`; `markFailed` / `markLoaded` only
feed the diagnostics counters (`AdUnits.failureCounts`). Logcat prints the
choice per load (`Ad interstitial attempt 1 -> …`).

Where to type these ids, with copy-paste blocks: `WHERE_TO_ADD_AD_IDS.md`.

```json
"ad_units": {
  "interstitial": [
    "__AD_UNIT_INTERSTITIAL__",
    "__AD_UNIT_ID__"
  ],
  "rewarded": "__AD_UNIT_REWARDED__"
}
```

A unit is accepted only if it matches `ca-app-pub-…/…` (16 digits / 10 digits).
Resolution order: placement pool → format pool → Remote Config `ad_unit_*` →
baked-in demo unit.

### 3.4 Placements — `placements` map (42 keys)

Each value is a map:

| Field | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | bool | `true` | Kill switch for this placement (also accepts plain `true`/`false`). |
| `format` | string | *(slot default)* | Banners: `banner_adaptive` / `banner_inline` / `banner_fixed`; native: `native` / `native_video`; full-screen: `interstitial` / `app_open` / `rewarded` / `rewarded_interstitial` / `alternate`. |
| `ad_unit` | string or array | `""` | Per-slot unit override (empty = format-level unit). An array is a pool. |
| `position` | string | `inline` / `bottom` | Render position — see 3.5. |
| `frequency` | int | *(unset)* | Reserved per-slot frequency cap. |

Accepted keys:

```
home.banner, home.native, browser.banner, browser.native,
downloads.banner, downloads.native, library.banner, library.native,
launcher.drawer.native, launcher.quick_tiles.native,
launcher.drawer.banner, launcher.home.banner,
apps.native, apps.banner, settings.banner, settings.native,
launcher.settings.banner, search.native,
language.banner, language.native.primary, language.native.secondary,
onboarding.banner, splash.app_open, resume.app_open,
download.complete.interstitial, browser.return.interstitial,
launcher.app_info.native, launcher.search.native, launcher.category.native,
messages.home.banner, messages.thread.native, messages.search.native,
messages.settings.native,
packages.install.banner, packages.uninstall.banner,
premium.offer.native, dashboard.native.secondary,
launcher.drawer.native.secondary, library.native.secondary,
aggressive.app_launch, aggressive.home_reward, launcher.start
```

Unknown keys are ignored. The legacy Remote Config `ad_placement_flags_json`
string is still honoured as `enabled` values when migrating.

### 3.5 Positions honoured today

| Placement(s) | Default | Honoured values | Effect |
| --- | --- | --- | --- |
| `launcher.home.banner` | `inline` | `inline`, `top`, `bottom` | Between page indicators and dock / under the clock / above the dock. |
| `launcher.drawer.native` | `bottom` | `bottom`, `top`, `inline` | After all apps / before the grid / between the first 16 apps and the rest. |
| `launcher.quick_tiles.native` | `bottom` | `bottom`, `top` | Below the quick-tile grid / above it. |
| full-screen placements | `fullscreen` | — | Informational only; full-screen ads have no position. |
| all other placements | `inline` / `after_content` / `top` / `bottom` | reserved | Stored and validated; those screens keep their built-in slot. |

Example — move the home banner to the top and switch it to a fixed banner:

```json
"launcher.home.banner": {
  "enabled": true,
  "format": "banner_fixed",
  "ad_unit": "",
  "position": "top"
}
```

### 3.6 Branding, theme, and content fields

| Field | Type | Default | Constraint | Purpose |
| --- | --- | --- | --- | --- |
| `app_display_name` | string | `__APP_LABEL_UNLOCKED__` | ≤ 40 chars | In-app display name. |
| `theme_primary_hex` | string | `#2563EB` | `#RRGGBB` / `#AARRGGBB` | Primary colour. |
| `theme_secondary_hex` | string | `#FE7338` | `#RRGGBB` / `#AARRGGBB` | Accent colour. |
| `theme_surface_hex` | string | `#FAFAFA` | `#RRGGBB` / `#AARRGGBB` | Surface colour. |
| `home_headline` | string | `Save videos for offline viewing` | ≤ 80 chars | Home headline. |
| `home_description` | string | `Paste a direct media link, …` | ≤ 180 chars | Home subtitle. |
| `browser_start_url` | string | `https://www.google.com` | must be HTTPS | Browser start page. |
| `home_shortcuts` | array | 18 items (see seed) | ≤ 24, unique hosts | Shortcut grid — `{label, url, icon}` maps. |
| `direct_download_enabled` | bool | `true` | | Direct-link downloader. |
| `site_shortcuts_enabled` | bool | `true` | | Site shortcut grid. |
| `launcher_home_favorites_limit` | int | `8` | `4`–`12` | Favourites on the launcher home page. |
| `launcher_drawer_columns` | int | `4` | `3`–`6` | App drawer columns. |

Accepted shortcut icons: `camera`, `public`, `music`, `chat`, `pin`, `at`,
`close`, `play`, `live`, `video`.

---

## 4. Operating the document

### 4.1 Read the live config (decrypted)

```bash
cd /home/boss/Works/the_destiniy/AD_FARM_V2
python3 tool/seed_firestore.py --get
```

`--get --raw` prints the raw Firestore fields (`p` only). A raw REST read also
shows the ciphertext only:

```
https://firestore.googleapis.com/v1/projects/__FIREBASE_PROJECT__/databases/default/documents/adfarm_config/v2_1_live_encrypted
```

Console: Firebase Console → Firestore → `adfarm_config` →
`v2_1_live_encrypted` → you see `p` as one long base64 string. That is
expected. Open `adfarm_manifest/index` to see which document is live and what
every other document is for.

### 4.2 Edit + reseed (the normal way to change config)

```bash
$EDITOR firestore/ad_config_v2.json     # change formats/units/positions/flags
python3 tool/seed_firestore.py          # writes the whole named bundle
```

One run writes:

| Write | What it is |
| --- | --- |
| `adfarm_config/v2_1_live_encrypted` | live config, single `p` |
| `ad_config/main_v2` | encrypted compatibility mirror |
| `adfarm_config/v2_0_legacy_encrypted` | v2.0 envelope, reference |
| `adfarm_config/v1_plaintext_fallback` | plaintext copy |
| `adfarm_examples/ad_unit_pools` | pool example |
| `adfarm_examples/fullscreen_chains` | chain example |
| `adfarm_manifest/index` + 4 metadata docs | human-readable catalog |

Running apps re-apply the live document within seconds via the snapshot
listener.

Write one document instead with `--collection` and `--document`:

```bash
python3 tool/seed_firestore.py --plaintext \
  --collection adfarm_config --document v1_plaintext_fallback
python3 tool/seed_firestore.py --legacy-envelope \
  --collection adfarm_config --document v2_0_legacy_encrypted
```

### 4.3 Console-only edits

You cannot hand-edit the encrypted live document — its only field is `p`.
Setting `p` to a hand-written value will fail the GCM tag check.

The **plaintext fallback is editable in the console**:
`adfarm_config/v1_plaintext_fallback`. It holds every config field in the clear.
If you edit it there, the app keeps using `v2_1_live_encrypted` while that
document exists, so delete `adfarm_config/v2_1_live_encrypted` (and the
`ad_config/main_v2` mirror) to make the app fall back to it. Reseed when you
want to go back to the encrypted path.

### 4.4 Verify the two crypto implementations agree

```bash
cd /home/boss/Works/the_destiniy/AD_FARM_V2
python3 - <<'PY' > /tmp/opencode/v2_payload.txt
import sys, json
sys.path.insert(0, 'tool')
import seed_firestore as sf
print(sf.encrypt_config(json.load(open('firestore/ad_config_v2.json')))['p'])
PY
dart run tool/verify_v2_crypto.dart /tmp/opencode/v2_payload.txt
```

Expected:

```
decrypted 32 fields, 42 placements, 10 ad units (key_id=__KEY_ID__, AES-256-GCM)
launch chain: [app_open, interstitial, rewarded, rewarded_interstitial]
home chain:   [rewarded, rewarded_interstitial, interstitial, app_open]
```

### 4.5 One-time setup (already done, kept for recovery)

```bash
firebase firestore:databases:create default --project __FIREBASE_PROJECT__ \
  --location asia-south1 --edition standard
firebase deploy --only firestore:rules --project __FIREBASE_PROJECT__
```

`firebase.json` must keep `"firestore": {"database": "default", …}`.

`tool/seed_firestore.py` authenticates with the **local Firebase CLI login**
(`~/.config/configstore/firebase-tools.json`) and refreshes the OAuth token
itself using the CLI's public OAuth client. It never prints tokens.

---

## 5. Emergency rollback

### 5.1 Turn the ad farm off immediately

The live document now has a plaintext **boolean** `ads_enabled` field beside
the encrypted `p` field. It overrides the encrypted value, so the fastest way
to kill ads is to edit that one boolean in the Firebase console:

Firebase Console → Firestore → `adfarm_config` → `v2_1_live_encrypted` →
set `ads_enabled` (Boolean) to `false`. Running devices apply it within
seconds via the realtime listener. Set it back to `true` (or delete the field
to hand control back to the encrypted config) when you want ads again.

The same toggle is available from the CLI, which preserves `p` with an update
mask:

```bash
python3 tool/seed_firestore.py --set-ads false
python3 tool/seed_firestore.py --set-ads true
python3 tool/seed_firestore.py --get   # shows the effective override
```

If you need to expose more fields for live editing, pick one of these older
options:

**Option 2 — delete the encrypted documents:**

Firebase Console → Firestore → delete
`adfarm_config/v2_1_live_encrypted` **and** `ad_config/main_v2`.

The app immediately falls back to `adfarm_config/v1_plaintext_fallback`, which
you *can* edit live. To turn ads off there: set `"ads_enabled": false` (or
`"aggressive_ads_enabled": false`). If you delete that too, it lands on the
original `ad_config/main`, then Remote Config.

**Option 3 — reseed with ads off:**

```bash
cd /home/boss/Works/the_destiniy/AD_FARM_V2
python3 - <<'PY'
import json
p='firestore/ad_config_v2.json'
c=json.load(open(p)); c['ads_enabled']=False; c['aggressive_ads_enabled']=False
json.dump(c, open(p,'w'), indent=2)
PY
python3 tool/seed_firestore.py
```

### 5.2 Restore every default

```bash
cd /home/boss/Works/the_destiniy/AD_FARM_V2
git checkout firestore/ad_config_v2.json 2>/dev/null || true
python3 tool/seed_firestore.py        # rewrites the whole named bundle
```

`firestore/ad_config_v2.json` is the source of truth and is committed with the
code.

### 5.3 Fall back to plaintext permanently

Delete `adfarm_config/v2_1_live_encrypted` and `ad_config/main_v2`. The app uses
`adfarm_config/v1_plaintext_fallback` and the settings tile shows
`Firestore (plaintext)`.

### 5.4 Fall back to Remote Config entirely

Delete every config document in the four-source chain. The app logs
`No Firestore config document exists; using Remote Config fallback.` and uses
the template:

```bash
firebase deploy --only remoteconfig    # pushes remoteconfig.template.json
```

### 5.5 If Firebase itself is broken

The app runs on the bundled defaults in `lib/config/remote_app_config.dart`.
For a **safe** fallback, set these Dart defaults to `false` before building:

```dart
bool _aggressiveAdsEnabled = false;
bool _aggressiveLaunchAdEnabled = false;
bool _aggressiveHomeRewardEnabled = false;
bool _aggressiveLauncherStartAdEnabled = false;
```

### 5.6 If the launcher is stuck or slow

Tap the drawer **refresh** icon or use **Settings → Refresh installed apps**
(both call `AppPlatform.getLaunchableApps(forceRefresh: true)`).

### 5.7 If the app shows `Firestore (plaintext)` after a v2 update

The ciphertext did not decrypt or the encrypted documents are missing. Check
logcat for `Encrypted ad_config could not be decrypted`. Usual causes:
passphrase/salt/iterations changed on only one side, or `p` was hand-edited.
Fix by re-running `tool/seed_firestore.py` after confirming the Dart and Python
constants match § 1.1.

---

## 6. Verification after a change

1. `flutter analyze` in `AD_FARM_V2` — must report 0 errors.
2. `python3 tool/seed_firestore.py --get` — decrypts and shows your edit.
3. Raw public REST read of `adfarm_config/v2_1_live_encrypted` — must show
   **only** the `p` field (no `ad_units`, no `placements`, no metadata).
4. Launch the app; logcat must show
   `Firestore config source: adfarm_config/v2_1_live_encrypted` and
   `Firestore ad_config applied: 42 placements, 10 ad units (AES-256-GCM, key_id=__KEY_ID__).`
5. Settings → refresh subtitle must read `Firestore v2 (AES-256-GCM)`.
6. Edit one visible value (e.g. `placements.launcher.home.banner.position` →
   `top`) in `firestore/ad_config_v2.json`, reseed; within seconds the running
   launcher re-applies it and the banner moves — no restart.
7. Put a dead unit in front of a working one in an `ad_units` list; the slot
   must still render after the first load fails (pool failover).
8. With `aggressive_ads_enabled=true` and the app set as default Home: tap an
   app → full-screen ad first; press Home → rewarded ad on return.
9. Delete `adfarm_config/v2_1_live_encrypted` and `ad_config/main_v2` → the app
   must fall back to `adfarm_config/v1_plaintext_fallback` and log
   `(plaintext)`; reseed to restore.

---

## 7. Known limitations

- **Whole-config encryption removes console editing of the live document.** Every
  config change to the encrypted document goes through
  `tool/seed_firestore.py`. The plaintext fallback
  (`adfarm_config/v1_plaintext_fallback`) is console-editable; delete the
  encrypted documents to use it (see § 5.1).
- **Key is in the APK.** The passphrase is a string literal in
  `lib/config/ad_crypto.dart`. R8 does not remove it. This hides the config from
  Firestore readers, not from APK reverse engineering.
- **Ad-unit pools are a failover aid, not a revenue multiplier.** One unit is
  used per session on purpose; sending the same impression to several units
  would split reporting and risk an AdMob policy violation.
- **Chain failover shows one ad per trigger.** The controller stops at the first
  format that has a loaded ad; it does not stack several full-screen ads in a
  row.
- **Not Keystore-backed.** A single document for all installs cannot use a
  per-device Keystore key without a backend that wraps a data key per device
  (Play Integrity + key unwrap). That is a separate architecture.
- **Named database.** The app and CLI must both select database `default`
  explicitly.
- **Dotted placement keys vs update masks.** Targeted REST patches need
  backtick-escaped field paths; full reseeds are the reliable path.
- **Positions beyond the launcher are reserved.** Only
  `launcher.home.banner`, `launcher.drawer.native`, and
  `launcher.quick_tiles.native` move today.
- **Demo units only.** Units in `ad_units` are Google demo units; they return
  test creatives and earn nothing.
- **PiP unit is inert.** The Flutter Google Mobile Ads plugin has no
  picture-in-picture ad format.
- **Home interception is launcher-scoped.** Only taps inside this launcher are
  intercepted; the app must be the default Home for the Home-return trigger.
- **Rewarded reward is not granted.** `onUserEarnedReward` is intentionally
  empty; the format is used as a forced full-screen ad.
- **Remote Config fallback interval.** Release builds poll at most every
  12 hours unless the user forces a refresh.
- **Policy.** The aggressive behaviour violates AdMob/Play policy. Keep the
  build private and test-only.
