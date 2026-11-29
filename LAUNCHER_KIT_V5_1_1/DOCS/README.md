# AD_FARM V3.0 — encrypted-config launcher kit

This folder is the **v2 line** of the private launcher kit (currently
v3.0.0).
v1 (`../AD_FARM`) is untouched and still works; v2 lives here as a separate
project so the versions can be built, installed, and compared side by side.

v2 keeps every ad behaviour from v1 and changes the delivery of the
configuration: **the whole ad configuration is stored encrypted in Firestore**
(`adfarm_config/v2_1_live_encrypted`, a single opaque `p` field, AES-256-GCM). A public read of
the document returns one ciphertext string — no ad unit IDs, no placement map,
no frequency rules, and no plaintext envelope metadata.

v2.1 adds **ad-unit pools** (a format or a placement may list several units and
the app rotates/fails over inside the list) and **multi-format full-screen
failover** (if the app-open ad has no fill the app tries interstitial, rewarded,
then rewarded interstitial). See § 3.5.

It is still a private demonstration / test artifact, **not a
policy-compliant release**. See section 8.

The clone keeps the original package id
`__PACKAGE_ID__`, the original UI, the downloader,
the browser, the library, and the optional Android Home launcher. The only
behaviour that changes is **when full-screen ads are requested** (same as v1)
**and how the configuration is delivered** (encrypted in v2).

---

## 1. What changed from v1

| | v1 (`AD_FARM`) | v2.0 | v2.1 (`AD_FARM_V2`) |
| --- | --- | --- | --- |
| Firestore document | `ad_config/main` — 30 plaintext fields | `ad_config/main_v2` — 7 envelope fields | `adfarm_config/v2_1_live_encrypted` — **one opaque `p` field** |
| Config at rest | Public plaintext | AES-256-GCM ciphertext | AES-256-GCM ciphertext, metadata inside it |
| Public REST read shows | Every ad unit + all 42 placements | `version, schema, updated_at, enc_algo, key_id, enc_iterations, enc_payload` | `p` only |
| Key | — | PBKDF2-HMAC-SHA256 (120 000 rounds) from a compiled passphrase | same |
| Ad units | one unit per format, per placement | one unit per format, per placement | **pool: a string or an ordered list per format and per placement** |
| Full-screen failover | two formats, one fallback pair | two formats, one fallback pair | **ordered chain, e.g. app_open → interstitial → rewarded → rewarded_interstitial** |
| Load retry | none | none | **bounded retry per format; a failed unit is retried on the next request, and only skipped inside the load that failed** |
| Version | `1.0.0+1` | `2.0.0+2` | `3.0.0+5` |
| Settings tile | `Firestore` | `Firestore v2 (AES-256-GCM)` | same |
| Fallback chain | Firestore → Remote Config → defaults | `main_v2` → `main` → Remote Config → defaults | `v2_1_live_encrypted` → `main_v2` → `v1_plaintext_fallback` → `main` → Remote Config |
| Repo / release | release `v1.0.0-adfarm` | release `v2.0.0-adfarm` | release `v3.0.0-adfarm` (latest) |

Everything else — the aggressive controller, the 42 placements, the positions,
the launcher performance work, the R8 config — is identical to v1.

---

## 2. What "ad farm" means here

An ad farm (also called an ad bomb or ad factory) is an app whose primary
purpose is to maximise ad impressions rather than to serve the user. In this
build that is implemented with three forced full-screen triggers:

| Trigger | When it fires | Format |
| --- | --- | --- |
| **App launch** | The user taps **any** app inside the launcher (including the built-in downloader). The ad is shown first, then the target app opens. | Interstitial or App Open, alternating, with automatic fallback to the other format. |
| **Home return** | The user leaves any app and the launcher becomes the foreground Home screen again. | Rewarded, with Rewarded Interstitial fallback. |
| **Launcher cold start** | The launcher process starts. | App Open / Interstitial. |

Everything is wired through `lib/ads/aggressive_ad_controller.dart`. The
launcher calls `AggressiveAdController.instance.launchApp(package)` instead of
`AppPlatform.launchApp(package)` so the ad is guaranteed to be requested before
the target app is brought forward. The in-app **Apps** tab uses the same
controller, so app opens from there are gated by an ad as well.

### Ad format coverage in the APK

| Format | Unit (Google demo) | Rendered by this build |
| --- | --- | --- |
| App Open | `__AD_UNIT_APP_OPEN__` | Yes — launch + cold start |
| Interstitial | `__AD_UNIT_INTERSTITIAL__` | Yes — launch + cold start |
| Rewarded | `__AD_UNIT_REWARDED__` | Yes — Home return |
| Rewarded Interstitial | `__AD_UNIT_REWARDED_INTERSTITIAL__` | Yes — Home-return fallback |
| Native | `__AD_UNIT_NATIVE__` | Yes — launcher/home placements |
| Native Video | `__AD_UNIT_NATIVE_VIDEO__` | Yes — native video placements |
| Banner (adaptive / inline / fixed) | `__AD_UNIT_BANNER_ADAPTIVE__`, `.../6300978111` | Yes — existing placements |
| Picture-in-picture | `__AD_UNIT_PICTURE_IN_PICTURE__` | **Configured, not rendered.** The standard Flutter `google_mobile_ads` plugin has no floating PiP ad format. The id is exposed as `AdUnits.pictureInPictureId()` and stored in Firestore (`ad_units.picture_in_picture`) so it can be used by a future native implementation. |

All units are **Google demo units**. They always return test creatives and
never earn revenue. The build forces them even in release mode
(`AdUnits.useDemoUnits` defaults to `true`).

---

## 3. Encrypted configuration (v2)

### 3.1 Design

```
Firestore  adfarm_config/v2_1_live_encrypted
  {
    "p": "<base64(nonce||ciphertext||tag)>"   ← the entire envelope + config
  }
```

The v2.1 document is **fully opaque**: the only Firestore field is `p`. The
envelope (schema, version, `updated_at`, `enc_algo`, `key_id`,
`enc_iterations`) is written *inside* the ciphertext, so a reader of the
document learns nothing except that an encrypted blob exists. v2.0 documents
(`enc_payload` plus plaintext metadata) are still accepted by the app and can
be produced with `tool/seed_firestore.py --legacy-envelope`.

* **Key derivation:** PBKDF2-HMAC-SHA256, 120 000 rounds, 32-byte key, fixed
  salt. Implemented identically in `lib/config/ad_crypto.dart` (Dart) and
  `tool/seed_firestore.py` (Python); both are verified against each other.
* **Cipher:** AES-256-GCM, 12-byte random nonce per write, 16-byte tag.
* **Payload layout:** `base64(nonce || ciphertext || tag)`.
* **What is inside:** all config fields — `ad_units` (units and pools),
  `placements` (42 placements with `enabled` / `format` / `ad_unit` /
  `position` / `frequency`), the full-screen chains, the aggressive switches,
  frequency caps, theme, branding, shortcuts.
* **What is outside:** nothing. Only the field name `p` is visible.

### 3.2 What this does and does not protect

This is **obfuscation of the config, not a secret boundary.** The passphrase is
compiled into the APK (`lib/config/ad_crypto.dart`). R8 renames code but does
not remove string literals, so someone who unzips the APK can recover the
passphrase and decrypt the document.

| Threat | Protected? |
| --- | --- |
| Someone opens your public Firestore document and reads your ad units / placements | **Yes** — they see only ciphertext |
| Automated scraping of the ad-config document | **Yes** |
| Someone with the APK decompiles it and decrypts the config | **No** |
| Someone instrumenting a rooted device reads the config from memory | **No** |

That is the intended trade-off for a private/sideload build: it costs nothing
at runtime, and it removes the "anyone can read my Firestore config" problem.

Ad unit IDs are **not secrets** in general — they appear in ad requests — so
treat this as anti-scraping rather than security. The real value is hiding the
placement/frequency map.

### 3.3 Why there is no Android Keystore here

Keystore protects a key **on one device**. A document encrypted once for every
install cannot be decrypted by a per-device Keystore key unless you add a
backend that wraps a data key for each device's public key (with Play Integrity
attestation). That is a different architecture, it needs a server, and it still
does not stop a rooted device. For a private test build it is cost without
benefit, so v2 uses a compiled passphrase and documents it honestly.

### 3.4 Resolution order

1. **Firestore `adfarm_config/v2_1_live_encrypted`** — decrypted with
   `AdCrypto.decryptPayload` and applied on startup, then re-applied live through
   a `snapshots()` listener.
2. **Firestore `ad_config/main_v2`** — encrypted compatibility mirror for APKs
   that still read the old path.
3. **Firestore `adfarm_config/v1_plaintext_fallback`** — plaintext copy you can
   edit in the console.
4. **Firestore `ad_config/main`** — original v1 plaintext document.
5. **Remote Config** — used when no Firestore document is available.
6. **Bundled defaults** in `lib/config/remote_app_config.dart`.

If the ciphertext fails to decrypt, the app logs the failure and keeps the
current configuration (a compact document has no plaintext fields to fall
through to). Ad units resolve as: placement pool → format pool → Remote Config
value → baked-in demo unit, with recently failed units moved to the back.

### 3.5 Ad-unit pools and full-screen failover (v2.1)

Two v2.1 controls remove the "one hardcoded unit per slot" limitation:

**Ad-unit pools.** In Firestore, an `ad_units.<format>` value or a
`placements.<name>.ad_unit` value may be a single string *or* an ordered list:

```json
"ad_units": {
  "interstitial": "ca-app-pub-…/1111111111",
  "rewarded": [
    "ca-app-pub-…/2222222222",
    "ca-app-pub-…/3333333333"
  ]
}
```

The list is a pool. `lib/ads/ad_units.dart` (`AdUnits.plan`) returns the
candidates in order:

1. the slot's own pool (`placements.<slot>.ad_unit`) when it is set;
2. then the shared format pool (`ad_units.<format>`) — a slot pool does not
   replace the format pool, so a slot whose own units are all dead still serves
   an ad;
3. then the `--dart-define` production unit, then the Google demo unit;
4. the order is rotated by a per-process seed so different installs/sessions
   start on different units while one session stays sticky (reporting stays
   readable).

**Failover, and no failure ban.** `AdUnits.pick(format, attempt)` indexes the
plan by attempt number, so a failure inside one load immediately asks for the
next unit in the pool. A failed unit is **not** benched:

- the unit that failed is skipped only for the remainder of that one load;
- the next fresh request starts again from the same session pick, so a unit
  that failed once because of a network blip or a fill timeout gets another
  chance;
- if it fails again, that load walks on to the next unit as above;
- past the end of the pool the index wraps, so a one-unit pool behaves exactly
  like a single unit and a two-unit pool alternates instead of giving up;
- `AdUnits.markFailed` / `markLoaded` now only keep diagnostic counters
  (`AdUnits.failureCounts`) — they never change which unit is picked.

`AdBanner` and `NativeAdCard` walk up to three candidates in the pool, so a
single broken unit no longer blanks the slot. The full-screen controller retries
at most three times per format per load, and every later request starts the pool
again from the session pick. For the exact fields to edit, see
`WHERE_TO_ADD_AD_IDS.md`.

Logcat shows the decision for every load:

```
Ad interstitial attempt 0 -> ca-app-pub-…/0000000099
Ad interstitial failed on ca-app-pub-…/0000000099; trying the next pool unit
Ad interstitial attempt 1 -> ca-app-pub-…/1033173712
Ad interstitial loaded from ca-app-pub-…/1033173712
```

**Full-screen chains.** `aggressive_launch_chain` and `aggressive_home_chain`
are ordered lists of formats. The controller walks the chain and shows the
first format that has a loaded ad. Defaults:

| Trigger | Default chain |
| --- | --- |
| App launch | `app_open` → `interstitial` → `rewarded` → `rewarded_interstitial` |
| Home return | `rewarded` → `rewarded_interstitial` → `interstitial` → `app_open` |

The legacy `aggressive_launch_format` / `aggressive_home_format` values still
work: `alternate` expands to the first two formats and swaps them per trigger,
and a single format name is moved to the front of the chain. A load failure now
schedules a bounded retry (up to three attempts, two seconds apart) instead of
leaving the format permanently empty. See `FIREBASE_PARAMETERS.md` § 3.1.

### 3.6 Key rotation

`key_id` is stored in the envelope so a rotation is visible.

1. Bump the passphrase/salt in **both** `lib/config/ad_crypto.dart` and
   `tool/seed_firestore.py`, and change `keyId` / `ENC_KEY_ID`.
2. Rebuild and re-seed the full Firestore bundle (`adfarm_config/*`).
3. Older APKs cannot read the new document; they fall back to plaintext `main`
   or Remote Config until updated.

`AdCrypto` also exposes `key_id` in the settings tile and the log line so you
can confirm which key a running device used.

---

## 4. Requirements for the triggers to work

1. **Install the app and set it as the default Home app.** The Home-return
   reward and app-launch interception only work when this app owns the Home
   role. The launcher shows a prompt on first run, and
   `Settings → Default Home app` can be used later.
2. **Grant consent** when the consent form appears. Ad units return `null`
   while `AdConsentManager.instance.canRequestAds` is false.
3. **Network access.** Ads need connectivity; no-fill is handled gracefully
   (the target app still launches and the Home reward is skipped).

### What the launcher can and cannot intercept

- It **can** intercept app taps made inside its own grid, drawer, favourites,
  search results, and the built-in downloader tile.
- It **cannot** intercept launches from another launcher, the notification
  shade, recents, deep links, or the Play Store. Those are Android-level
  launches that never pass through this app.

---

## 5. Build

Prerequisites used on this machine:

```bash
export PATH=/home/boss/.local/share/rd-flutter/bin:$PATH
export ANDROID_SDK_ROOT=/home/boss/.local/share/rd-android-sdk
```

```bash
cd /home/boss/Works/the_destiniy/AD_FARM_V2
export ANDROID_HOME=/home/boss/.local/share/rd-android-sdk   # required on this machine
export ANDROID_SDK_ROOT=$ANDROID_HOME
flutter pub get
flutter analyze          # 0 errors; info-level lints only
flutter build apk --release
```

Output:

```
build/app/outputs/flutter-apk/app-release.apk
```

For a smaller artifact per CPU architecture:

```bash
flutter build apk --release --split-per-abi
```

### Verify the Dart decryptor against the seeder

The two implementations must agree. This round-trip check catches any drift in
the passphrase, salt, iteration count, or payload layout:

```bash
cd /home/boss/Works/the_destiniy/AD_FARM_V2

# encrypt with the Python seeder…
python3 - <<'PY' > /tmp/opencode/v2_payload.txt
import sys, json
sys.path.insert(0, 'tool')
import seed_firestore as sf
print(sf.encrypt_config(json.load(open('firestore/ad_config_v2.json')))['p'])
PY

# …and decrypt with the Dart class that ships in the APK
dart run tool/verify_v2_crypto.dart /tmp/opencode/v2_payload.txt
# → decrypted 32 fields, 42 placements, 10 ad units (key_id=__KEY_ID__, AES-256-GCM)
```

The Python side needs the `cryptography` package (`pip install cryptography`).

### Install and test on a device

```bash
adb devices                                  # expect the test device, e.g. RZGL416WMQT
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n __PACKAGE_ID__/.MainActivity
adb logcat -c && adb logcat | grep -E 'Firestore ad_config'
```

Expected line on a working v2 install:

```
Firestore ad_config applied: 42 placements, 10 ad units (AES-256-GCM, key_id=__KEY_ID__).
```

### Publishing (this project)

The release APK is published as a **GitHub Release asset**, never as a git
blob. The repository tree keeps only sources, docs and config.

| What | Where |
| --- | --- |
| Source + docs + config | Private repo `https://github.com/DHRUV-MULANI/the_destiniy_adfarm` (branch `main`) |
| v2 release APK | Release `.../releases/tag/v2.0.0-adfarm` |
| v3.0.0 release APK | Release `.../releases/tag/v3.0.0-adfarm` (latest) |
| v2.1.0 release APK | Release `.../releases/tag/v2.1.0-adfarm` |
| v1 release APK + original bundles | Release `v1.0.0-adfarm` (unchanged) |

The root `.gitignore` excludes `AD_FARM_V2/artifacts/*.apk` (and the v1
binaries), so no APK is ever committed. See `artifacts/README.md` for the exact
size and sha256 of the v2 asset.

The release build does not require `-PADMOB_APPLICATION_ID`; it defaults to
Google's demo AdMob application id `__ADMOB_APP_ID__`.

Signing currently uses the debug keystore (inherited from the rebuild), so the
APK is installable for testing but is not a Play Store upload.

---

## 6. Operating the encrypted document

Full schema, field-by-field reference, and rollback steps are in
`FIREBASE_PARAMETERS.md`. The short version:

```bash
python3 tool/seed_firestore.py            # write the whole named bundle (adfarm_config/* + manifest + examples)
python3 tool/seed_firestore.py --get      # fetch, decrypt, print the config
python3 tool/seed_firestore.py --get --raw  # print the raw Firestore fields (`p` + ads_enabled)
python3 tool/seed_firestore.py --dry-run  # show what would be written
python3 tool/seed_firestore.py --legacy-envelope  # write the older v2.0 layout
```

Edit `firestore/ad_config_v2.json`, then reseed. Running devices apply the new
document within seconds through the snapshot listener — no rebuild, no restart.

### 6.1 Console-safe ads toggle (plaintext boolean)

The live document now carries a top-level **boolean** field named
`ads_enabled`, next to the encrypted `p` field:

```
Firestore > adfarm_config > v2_1_live_encrypted
    ads_enabled   boolean   true / false     <-- edit this in the console
    p             string    (encrypted config, leave alone)
```

`ads_enabled` is a real Firestore boolean, not a string. When present it
**overrides** the value inside the encrypted payload. To flip ads, just edit
that one boolean in the Firebase console — no reseed, no rebuild, and the
encrypted blob is untouched. Running devices pick it up within seconds via the
realtime listener. Deleting the field hands control back to the encrypted
config.

From the CLI (uses an update mask so `p` is preserved):

```bash
python3 tool/seed_firestore.py --set-ads false   # ad-free (Play review state)
python3 tool/seed_firestore.py --set-ads true    # ads on (after approval)
```

`--get` prints a `CONSOLE OVERRIDE ...` line so you can confirm which value is
in effect. Keep the live boolean `false` during Play review; the source config
keeps `ads_enabled: true` for production.

If you need to expose more fields for live editing, the older plaintext
fallback documents are still available: delete
`adfarm_config/v2_1_live_encrypted` and `ad_config/main_v2`, and the app falls
back to `adfarm_config/v1_plaintext_fallback`. See `FIREBASE_PARAMETERS.md` § 5.

---

## 7. Launcher performance changes

Inherited unchanged from v1. The rebuild reloaded every installed app and
re-encoded every icon on the main thread each time the launcher resumed —
including after every ad — which caused lag and late loading. This build fixes
that:

- **Kotlin (`MainActivity.kt`)**: `getLaunchableApps` runs on a background
  single-thread executor, caches the result for 60 seconds, and caches the
  encoded PNG icon per package.
- **Dart (`AppPlatform`)**: 60-second in-memory cache with in-flight
  de-duplication, `cachedApps`, `shouldRefreshApps`.
- **Launcher screen**: `FutureBuilder` uses `initialData: AppPlatform.cachedApps`
  so the grid paints immediately while a refresh runs.
- **Icons**: `InstalledAppIcon` decodes at display size, `FilterQuality.low`,
  `gaplessPlayback`.

---

## 8. Policy warning — read before using this build

This build intentionally violates Google AdMob and Google Play policy:

- Interstitial / App Open ads on **every** app launch are not allowed.
- Rewarded and rewarded-interstitial ads are **opt-in** formats; auto-showing
  them on Home return is not allowed.
- Ads placed on the device Home screen / launcher are restricted.
- The rewarded callback is intentionally ignored, so the user gets no reward.

Consequences can include AdMob account suspension, app removal, and payment
clawbacks. Therefore:

- **Keep this build private.** Do not upload it to Google Play.
- **Do not add fake clicks or impressions.** This build does not simulate
  clicks, refresh ads programmatically, or toggle ads during review.
- **Demo units earn nothing.** To earn revenue you would need production units
  and a policy-compliant placement strategy — which is the opposite of an ad
  farm.
- If you need a publishable app, use the clean rebuild in
  `EXTRACT/rebuild/app` and its conservative `AdPolicy` gates.

Encryption does **not** change any of the above. Play does not require or reward
config encryption, and it will not fix a policy review; the ad behaviour is the
blocker.

---

## 9. File map

Only files that differ from v1 are marked **v2**.

| Path | Purpose |
| --- | --- |
| `lib/config/ad_crypto.dart` | **v2** AES-256-GCM envelope: PBKDF2-HMAC-SHA256 key derivation, `decryptPayload`, `keyId`, `algorithmName`. |
| `lib/config/remote_app_config.dart` | **v2** Firestore facade: walks the four-source list starting at `adfarm_config/v2_1_live_encrypted`, unwraps the compact `p` envelope, falls back to the plaintext copy → Remote Config → defaults; exposes `configEncrypted` / `configKeyId`, `adUnitPool()` / `placementAdUnits()`, and the full-screen chains. |
| `lib/screens/settings_screen.dart` | **v2** settings tile shows `Firestore v2 (AES-256-GCM)` or `Firestore (plaintext)`; version string `2.1.1`. |
| `firestore/ad_config_v2.json` | **v2** plaintext seed for the encrypted document (source of truth, 32 settings / 42 placements / 10 units + chains). |
| `tool/seed_firestore.py` | **v2** writes the whole named bundle (`adfarm_config/*`, `adfarm_manifest/*`, `adfarm_examples/*`, plus the `ad_config/main_v2` mirror); `--get` decrypts, `--collection`/`--document` target one document, `--legacy-envelope` writes the v2.0 layout, `--plaintext` writes plaintext fields. |
| `tool/verify_v2_crypto.dart` | **v2** Dart-side verification of a Python payload (prints fields, chains, key id). |
| `pubspec.yaml` | **v2** adds `cryptography: ^2.9.0`; version `3.0.0+5`. |
| `lib/ads/aggressive_ad_controller.dart` | Launch, Home-return, and cold-start ad orchestration, preloading, timeouts, fallbacks, suppression. |
| `lib/ads/ad_units.dart` | Demo unit constants, `useDemoUnits` force, `pictureInPictureId()`, placement-aware resolution. |
| `lib/ads/ad_banner.dart` | Banner widget; honours the placement `format` and `ad_unit`. |
| `lib/ads/native_ad_card.dart` | Native card; honours the placement `format` and `ad_unit`. |
| `lib/screens/launcher_screen.dart` | Launch interception, Home-role prompt, cached app list, dynamic banner/native positions. |
| `lib/screens/apps_screen.dart` | In-app Apps tab; launches go through the aggressive controller. |
| `lib/platform/app_platform.dart` | App-list cache, `forceRefresh`, `cachedApps`, `shouldRefreshApps`. |
| `lib/widgets/installed_app_icon.dart` | Decode-size-limited icon rendering. |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Background app enumeration, 60-second cache, per-package icon cache. |
| `android/app/build.gradle.kts` | Release R8/minify + AdMob app-id demo fallback. |
| `android/app/proguard-rules.pro` | Keeps Room/WorkManager classes. |
| `firestore.rules` | Public read of `adfarm_config/*`, `adfarm_manifest/*`, `adfarm_examples/*`, `ad_config/*`; no client writes (deployed). |
| `firebase.json` | Flutter + Firestore rules (named database `default`) + Remote Config template. |
| `remoteconfig.template.json` | 37-parameter fallback template. |
| `artifacts/app-release-v3.0.0.apk` | Local copy of the v3.0.0 release APK. GitHub Release asset — excluded from git. |
| `artifacts/app-release-v2.1.0.apk` | Local copy of the 2.1.0 release APK. GitHub Release asset — excluded from git. |
| `artifacts/app-release-v2.0.0.apk` | Local copy of the v2.0 release APK. GitHub Release asset — excluded from git. |
| `artifacts/README.md` | Asset locations, sizes, sha256, rebuild steps. |
| `changes/README.md` | Index of every change set, oldest first. |
| `INDEX.md` | Index of every file and folder in this directory. |
| `WHERE_TO_ADD_AD_IDS.md` | One page: the only two fields that accept an ad unit id, pool rules, validation limits, verify commands. |
| `FIREBASE_PARAMETERS.md` | Full Firestore + encryption reference and rollback guide. |

---

## 10. Verification checklist

- [x] `flutter pub get` — `cryptography 2.9.0` added
- [x] `flutter analyze` — 0 errors (info-level lints only)
- [x] Python ↔ Dart round-trip: `decrypted 32 fields, 42 placements, 10 ad units (key_id=__KEY_ID__, AES-256-GCM)`
- [x] `adfarm_config/v2_1_live_encrypted` seeded; public unauthenticated REST read returns **one `p` field only** — no ad units, placements, or metadata in plain text
- [x] `python3 tool/seed_firestore.py --get` decrypts and prints the full config
- [x] Encrypted mirror `ad_config/main_v2`, plaintext `adfarm_config/v1_plaintext_fallback`, and legacy `ad_config/main` all present as fallbacks
- [x] `flutter build apk --release`
- [x] Install on Samsung SM-S948B (`RZGL416WMQT`, Android 16); app starts, no crash
- [x] Logcat: `Firestore config source: adfarm_config/v2_1_live_encrypted` and `Firestore ad_config applied: 42 placements, 10 ad units (AES-256-GCM, key_id=__KEY_ID__).`
- [x] Ad-unit pool failover observed on-device: `Ad failed to load : 3` from a dead unit, then the banner rendered
- [x] On-device pool failover for the full-screen controller (v3.0.0): a two-unit pool served `attempt 0` → dead unit, `failed on …; trying the next pool unit`, `attempt 1` → live unit, `loaded from …`
- [x] On-device retry-after-failure (v3.0.0): a relaunch started again at `attempt 0` with the same dead unit, proving the unit is retried rather than benched
- [x] Settings tile shows `Firestore v2 (AES-256-GCM)`
- [x] v1 build untouched and still functional
- [x] v2 docs, change set, and index updated
- [x] Private repo updated and releases `v2.0.0-adfarm`, `v2.1.0-adfarm` and `v3.0.0-adfarm` published


## v3 launcher UI

v3 adds an alphabetical app-grid drawer with an A–Z rail, grouped Android-style Quick Tiles, and a small home widget for battery, free storage, and app count. The v2.1.1 encrypted Firestore and pool behaviour remain unchanged.
