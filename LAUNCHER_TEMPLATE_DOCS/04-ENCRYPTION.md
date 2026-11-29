# Encryption in this launcher

There are two separate questions people mix together:

1. Config encryption: hiding the Firestore config from casual scraping.
2. Source/IP protection: stopping someone from reading or copying the app code.

This launcher implements (1). It does not provide (2) in a cryptographic sense.

## 1. What is implemented

| Item | Value / location |
| --- | --- |
| Algorithm | AES-256-GCM |
| Key derivation | PBKDF2-HMAC-SHA256, 120000 iterations |
| Dart implementation | `lib/config/ad_crypto.dart` |
| Python implementation | `tool/seed_firestore.py` (`derive_key`, `encrypt_config`) |
| CLI helper | `tool/adfarm_crypto.py` |
| Round-trip check | `tool/verify_v2_crypto.dart` |
| Key id | `keyId` in Dart, `ENC_KEY_ID` in Python, also stored as envelope metadata |
| Payload field | `p` in `adfarm_config/v2_1_live_encrypted` |
| Payload layout | base64(`nonce(12 bytes) || ciphertext || tag(16 bytes)`) |

The envelope also records algorithm/key id/iterations in Firestore docs so a
rotation is visible.

## 2. What encryption protects here

It stops casual reading of the ad-farm config in Firestore, so someone opening
the console or querying the public read API cannot instantly see every ad unit,
placement, pool and threshold.

It does NOT keep the config secret from a determined attacker:
- The passphrase, salt and key are compiled into the APK.
- R8/obfuscation raises the effort but does not make the key secret.
- Anyone who can reverse the app can decrypt the payload.

For genuinely secret values (API secrets, signing keys, private tokens), use a
backend. Do not ship them in a mobile app, encrypted or not.

## 3. Runtime source order

`lib/config/remote_app_config.dart` reads:

1. `adfarm_override/live_config` — plaintext, console-editable, authoritative.
2. `adfarm_config/v2_1_live_encrypted` — `p` encrypted fallback.
3. `ad_config/main_v2` — older encrypted mirror.
4. `adfarm_config/v1_plaintext_fallback` — older plaintext fallback.
5. `ad_config/main` — original v1 plaintext.

Console fields from the override are applied field-by-field over the decrypted
baseline. `ad_units` and `placements` are deep-merged, so editing one ad format
or one placement does not erase the others.

This means the app can still be controlled from the Firebase console in
plaintext while encryption remains a build-time fallback.

## 4. Rotation / per-app keys

For a derived app, never reuse the current passphrase/salt/keyId.

1. Generate new `passphrase`, `salt` and `keyId`.
2. Change both sides:
   - `lib/config/ad_crypto.dart`: `keyId`, `_passphrase`, `_salt`, `iterations`.
   - `tool/seed_firestore.py`: `ENC_KEY_ID`, `ENC_PASSPHRASE`, `ENC_SALT`,
     `ENC_ITERATIONS`.
3. Re-encrypt the source config and write the new `p`.
4. Update `adfarm_manifest/index` metadata for the new key id.
5. Verify with `tool/adfarm_crypto.py` and `tool/verify_v2_crypto.dart`.
6. Rebuild the APK; old APKs cannot decrypt the new payload unless they also
   carry the new key, which they will not.

Key rotation is an APK update, not a console-only edit.

## 5. Source/IP protection

- Dart is AOT-compiled; your `.dart` source is not shipped inside the APK.
- Keep the template repo private if you do not want the source shared.
- Release builds use R8/minify; keep the ProGuard rules needed by Firebase,
  Room/WorkManager and ads.
- If you distribute a reusable module, an AAR plus a compiled Dart package
  reveals far less than a source repo.
- Do not confuse "encrypted config" with "encrypted source".

## 6. What not to do

- Do not paste real secrets into Firestore plaintext fields.
- Do not reuse Google demo ad unit IDs in production.
- Do not change only the Dart key and forget the Python key, or vice versa.
- Do not assume the Firestore key is safe just because it is AES-256-GCM.
- Do not disable the plaintext override if you still need console editing.
