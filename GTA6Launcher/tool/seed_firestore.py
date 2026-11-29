#!/usr/bin/env python3
"""Seed or inspect the AD_FARM Firestore layout (v2.1).

The app reads the first configuration document that exists, in fallback order:

  1. ``adfarm_config/v2_1_live_encrypted``      live, single opaque ``p`` field
  2. ``ad_config/main_v2``                      compatibility mirror
  3. ``adfarm_config/v1_plaintext_fallback``    console-editable plaintext
  4. ``ad_config/main``                         original v1 plaintext document

A normal run writes the whole named bundle: both encrypted documents, the
plaintext fallback, ``adfarm_manifest/*`` (a plaintext catalog naming every
document) and ``adfarm_examples/*`` (copy-paste pool/chain examples).

The entire config is one AES-256-GCM ciphertext. The key is derived with
PBKDF2-HMAC-SHA256 using the same passphrase, salt, and iteration count as
``lib/config/ad_crypto.dart``. The passphrase ships in the APK, so this hides
ad units and placements from casual inspection of the public document; it is
not a real secret boundary.

This uses the local Firebase CLI login instead of committing a service-account
key. It never prints the access token.

Examples:
  python3 tool/seed_firestore.py                    # write the full named bundle
  python3 tool/seed_firestore.py --dry-run          # show every write
  python3 tool/seed_firestore.py --get              # decrypt the live document
  python3 tool/seed_firestore.py --get --raw        # print raw Firestore fields
  python3 tool/seed_firestore.py --get --collection adfarm_config \
      --document v1_plaintext_fallback              # inspect the plaintext copy
  python3 tool/seed_firestore.py --plaintext \
      --collection adfarm_config \
      --document v1_plaintext_fallback              # write one plaintext doc
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PROJECT = "gta6-ready-now-k9m3p7"
DATABASE = "default"

# Human-readable Firestore layout (v4).
#   adfarm_override/live_config             ← authoritative plaintext, read FIRST
#   adfarm_config/v2_1_live_encrypted      ← encrypted build baseline (fallback)
#   adfarm_config/v2_0_legacy_encrypted    ← v2.0 envelope, reference/rollback
#   adfarm_config/v1_plaintext_fallback    ← older plaintext fallback
#   adfarm_manifest/index                  ← plaintext catalog of everything
#   adfarm_manifest/<document>             ← one metadata doc per config doc
#   adfarm_examples/ad_unit_pools          ← copy-paste pool example
#   adfarm_examples/fullscreen_chains      ← copy-paste chain example
OVERRIDE_COLLECTION = "adfarm_override"
OVERRIDE_DOCUMENT = "live_config"
LIVE_COLLECTION = "adfarm_config"
LIVE_DOCUMENT = "v2_1_live_encrypted"
LEGACY_V2_DOCUMENT = "v2_0_legacy_encrypted"
PLAINTEXT_FALLBACK_DOCUMENT = "v1_plaintext_fallback"
MANIFEST_COLLECTION = "adfarm_manifest"
EXAMPLES_COLLECTION = "adfarm_examples"

# Compatibility mirror that older v2/v2.1 APKs already read.
COMPAT_COLLECTION = "ad_config"
COMPAT_DOCUMENT = "main_v2"
LEGACY_COLLECTION = "ad_config"
LEGACY_DOCUMENT = "main"

COLLECTION = LIVE_COLLECTION
DOCUMENT = LIVE_DOCUMENT
CONFIGSTORE = Path.home() / ".config/configstore/firebase-tools.json"
CONFIG_FILE = ROOT / "firestore" / "ad_config_v2.json"
API_BASE = "https://firestore.googleapis.com/v1"

# Must match lib/config/ad_crypto.dart.
ENC_ALGORITHM = "AES-256-GCM"
ENC_KEY_ID = "gta6-key-1"
ENC_PASSPHRASE = "9a7be298de8a116c6d395bb9851494198627a9b2350b2a65410132ed4cc939e9"
ENC_SALT = b"d553e3a9ad7343c9f92f8596e4236a2e"
ENC_ITERATIONS = 120000
ENC_NONCE_BYTES = 12


def firebase_cli_oauth_client() -> tuple[str, str]:
    """Return the public OAuth client the Firebase CLI uses.

    The values are not user secrets; they are the CLI's own installed-app
    client. Environment variables win so a different CLI build can be used.
    """
    client_id = os.environ.get("FIREBASE_CLIENT_ID", "")
    client_secret = os.environ.get("FIREBASE_CLIENT_SECRET", "")
    if client_id and client_secret:
        return client_id, client_secret

    api_js = Path.home() / ".local/lib/node_modules/firebase-tools/lib/api.js"
    if api_js.exists():
        text = api_js.read_text(encoding="utf-8", errors="replace")
        id_match = re.search(
            r'envOverride\(\s*"FIREBASE_CLIENT_ID"\s*,\s*"([^"]+)"\s*\)', text
        )
        secret_match = re.search(
            r'envOverride\(\s*"FIREBASE_CLIENT_SECRET"\s*,\s*"([^"]+)"\s*\)',
            text,
        )
        if id_match and secret_match:
            return id_match.group(1), secret_match.group(1)

    # Last-resort values from the installed firebase-tools release. They are
    # public CLI identifiers, not project credentials.
    return (
        "563584335869-fgrhgmd47bqnekij5i8b5pr03ho849e6.apps.googleusercontent.com",
        "j9iVZfS8kkCEFUPaAeJV0sAi",
    )


def access_token() -> str:
    if not CONFIGSTORE.exists():
        raise SystemExit("Firebase CLI login not found. Run: firebase login")
    state = json.loads(CONFIGSTORE.read_text(encoding="utf-8"))
    tokens = state.get("tokens") or {}
    token = tokens.get("access_token")
    expires_at = float(tokens.get("expires_at") or 0) / 1000.0
    if token and expires_at > time.time() + 60:
        return token

    refresh_token = tokens.get("refresh_token")
    if not refresh_token:
        raise SystemExit(
            "Firebase CLI token has expired and no refresh token is stored. "
            "Run: firebase login --reauth"
        )
    client_id, client_secret = firebase_cli_oauth_client()
    payload = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "client_secret": client_secret,
            "refresh_token": refresh_token,
            "grant_type": "refresh_token",
        }
    ).encode()
    request = urllib.request.Request(
        "https://oauth2.googleapis.com/token",
        data=payload,
        method="POST",
        headers={"Content-Type": "application/x-www-form-urlencoded"},
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            refreshed = json.load(response)
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", "replace")
        raise SystemExit(
            f"Could not refresh the Firebase CLI token (HTTP {error.code}): "
            f"{detail[:300]}"
        ) from error
    token = refreshed.get("access_token")
    if not token:
        raise SystemExit("Token refresh returned no access_token.")
    return token


def utc_now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace(
        "+00:00", "Z"
    )


def derive_key() -> bytes:
    """PBKDF2-HMAC-SHA256 key. Must match AdCrypto in the Dart app."""
    try:
        from cryptography.hazmat.primitives import hashes
        from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
    except ImportError as error:  # pragma: no cover - environment guard
        raise SystemExit(
            "The 'cryptography' package is required for v2 encryption. "
            "Install it with: pip install cryptography"
        ) from error
    kdf = PBKDF2HMAC(
        algorithm=hashes.SHA256(),
        length=32,
        salt=ENC_SALT,
        iterations=ENC_ITERATIONS,
    )
    return kdf.derive(ENC_PASSPHRASE.encode("utf-8"))


def encrypt_config(config: dict, *, compact: bool = True) -> dict:
    """Wrap a plaintext config in an AES-256-GCM envelope.

    ``compact=True`` (default) writes a **fully opaque** document: the only
    Firestore field is ``p``, and the schema/version/key metadata lives inside
    the ciphertext. ``compact=False`` writes the older v2 layout (plaintext
    metadata plus ``enc_payload``) and is kept only for compatibility.
    """
    try:
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    except ImportError as error:  # pragma: no cover - environment guard
        raise SystemExit(
            "The 'cryptography' package is required for v2 encryption. "
            "Install it with: pip install cryptography"
        ) from error

    nonce = os.urandom(ENC_NONCE_BYTES)
    envelope = {
        "version": 2,
        "schema": "ad_config.v2",
        "updated_at": utc_now(),
        "enc_algo": ENC_ALGORITHM,
        "key_id": ENC_KEY_ID,
        "enc_iterations": ENC_ITERATIONS,
        "config": config,
    }
    plaintext = json.dumps(envelope, separators=(",", ":"), sort_keys=True).encode(
        "utf-8"
    )
    ciphertext = AESGCM(derive_key()).encrypt(nonce, plaintext, None)
    payload = base64.b64encode(nonce + ciphertext).decode("ascii")
    if compact:
        return {"p": payload}
    return {
        "version": 2,
        "schema": "ad_config.v2",
        "updated_at": envelope["updated_at"],
        "enc_algo": ENC_ALGORITHM,
        "key_id": ENC_KEY_ID,
        "enc_iterations": ENC_ITERATIONS,
        "enc_payload": payload,
    }


def unwrap_config(clear: dict) -> dict:
    """Returns the config body from a decrypted envelope (or the map itself)."""
    body = clear.get("config")
    return body if isinstance(body, dict) else clear


def decrypt_payload(payload: str) -> dict:
    try:
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    except ImportError as error:  # pragma: no cover - environment guard
        raise SystemExit(
            "The 'cryptography' package is required to decrypt the document."
        ) from error
    raw = base64.b64decode(payload)
    if len(raw) <= ENC_NONCE_BYTES:
        raise SystemExit("enc_payload is too short to be a valid envelope.")
    nonce, ciphertext = raw[:ENC_NONCE_BYTES], raw[ENC_NONCE_BYTES:]
    clear = AESGCM(derive_key()).decrypt(nonce, ciphertext, None)
    return json.loads(clear.decode("utf-8"))


def to_firestore_value(value):
    if isinstance(value, bool):
        return {"booleanValue": value}
    if isinstance(value, int) and not isinstance(value, bool):
        return {"integerValue": str(value)}
    if isinstance(value, float):
        return {"doubleValue": value}
    if isinstance(value, str):
        return {"stringValue": value}
    if value is None:
        return {"nullValue": None}
    if isinstance(value, list):
        return {"arrayValue": {"values": [to_firestore_value(v) for v in value]}}
    if isinstance(value, dict):
        return {
            "mapValue": {
                "fields": {str(k): to_firestore_value(v) for k, v in value.items()}
            }
        }
    raise TypeError(f"Unsupported Firestore value: {type(value)!r}")


def from_firestore_value(value):
    if "booleanValue" in value:
        return value["booleanValue"]
    if "integerValue" in value:
        return int(value["integerValue"])
    if "doubleValue" in value:
        return float(value["doubleValue"])
    if "stringValue" in value:
        return value["stringValue"]
    if "nullValue" in value:
        return None
    if "arrayValue" in value:
        return [
            from_firestore_value(v) for v in value["arrayValue"].get("values", [])
        ]
    if "mapValue" in value:
        return {
            k: from_firestore_value(v)
            for k, v in value["mapValue"].get("fields", {}).items()
        }
    raise TypeError(f"Unsupported Firestore value: {value!r}")


def fields_to_dict(fields: dict) -> dict:
    return {k: from_firestore_value(v) for k, v in fields.items()}


def document_url(project: str, collection: str, document: str) -> str:
    return (
        f"{API_BASE}/projects/{project}/databases/{DATABASE}/documents/"
        f"{collection}/{document}"
    )


def collection_url(project: str, collection: str) -> str:
    return (
        f"{API_BASE}/projects/{project}/databases/{DATABASE}/documents/"
        f"{collection}"
    )


def request_json(url: str, token: str, *, method: str, body=None):
    data = None
    headers = {"Authorization": f"Bearer {token}"}
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=45) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", "replace")
        return error.code, {"error": detail}


def write_document(
    project: str,
    token: str,
    collection: str,
    document: str,
    values: dict,
) -> tuple[bool, str]:
    """Upserts one document. PATCH is an upsert in the Firestore REST API."""
    url = document_url(project, collection, document)
    body = {
        "fields": {str(k): to_firestore_value(v) for k, v in values.items()}
    }
    status, payload = request_json(url, token, method="PATCH", body=body)
    if status in (200, 201):
        return True, f"seeded {collection}/{document} ({len(values)} fields)"
    if status == 404:
        create_url = collection_url(project, collection) + f"?documentId={document}"
        status, payload = request_json(create_url, token, method="POST", body=body)
        if status in (200, 201):
            return True, f"created {collection}/{document} ({len(values)} fields)"
    return False, f"{collection}/{document} failed (HTTP {status}): {payload}"


def set_boolean_field(
    project: str,
    token: str,
    collection: str,
    document: str,
    field: str,
    value: bool,
) -> tuple[bool, str]:
    """Updates one boolean field with an update mask, preserving all others.

    The live document's encrypted `p` field must survive a toggle, so this uses
    ``updateMask.fieldPaths`` instead of a full-document PATCH.
    """
    url = document_url(project, collection, document)
    url += "?" + urllib.parse.urlencode({f"updateMask.fieldPaths": field})
    body = {"fields": {field: to_firestore_value(value)}}
    status, payload = request_json(url, token, method="PATCH", body=body)
    if status in (200, 201):
        return True, f"set {collection}/{document}.{field} = {str(value).lower()}"
    return (
        False,
        f"set {field} on {collection}/{document} failed "
        f"(HTTP {status}): {payload}",
    )


def _document_meta(
    collection: str,
    document: str,
    purpose: str,
    config: dict,
    *,
    encrypted: bool,
    layout: str,
) -> dict:
    ad_units = config.get("ad_units") or {}
    placements = config.get("placements") or {}
    return {
        "collection": collection,
        "document": document,
        "purpose": purpose,
        "encrypted": encrypted,
        "layout": layout,
        "key_id": ENC_KEY_ID if encrypted else None,
        "algorithm": ENC_ALGORITHM if encrypted else None,
        "updated_at": utc_now(),
        "settings": len(config),
        "placements": len(placements),
        "ad_units": sum(
            len(value) if isinstance(value, list) else 1
            for value in ad_units.values()
        ),
        "launch_chain": config.get("aggressive_launch_chain"),
        "home_chain": config.get("aggressive_home_chain"),
    }


def build_manifest(project: str, config: dict, payload_chars: int) -> dict:
    """Plaintext catalog that names every document and what it is for."""
    placements = config.get("placements") or {}
    ad_units = config.get("ad_units") or {}
    pools = {
        key: value for key, value in ad_units.items() if isinstance(value, list)
    }
    override = f"{OVERRIDE_COLLECTION}/{OVERRIDE_DOCUMENT}"
    live = f"{LIVE_COLLECTION}/{LIVE_DOCUMENT}"
    compat = f"{COMPAT_COLLECTION}/{COMPAT_DOCUMENT}"
    legacy_v2 = f"{LIVE_COLLECTION}/{LEGACY_V2_DOCUMENT}"
    plaintext = f"{LIVE_COLLECTION}/{PLAINTEXT_FALLBACK_DOCUMENT}"
    v1 = f"{LEGACY_COLLECTION}/{LEGACY_DOCUMENT}"
    return {
        "title": "AD_FARM V4 Firestore catalog",
        "purpose": (
            "Identifies every Firestore document used by the launcher kit. "
            "The app reads the first document that exists, in fallback order. "
            "This catalog is documentation only; the app never reads it."
        ),
        "generated_at": utc_now(),
        "project": project,
        "database": DATABASE,
        "app_version": "4.1.1+14",
        "active_document": override,
        "fallback_order": [override, live, compat, plaintext, v1],
        "encryption": {
            "algorithm": ENC_ALGORITHM,
            "kdf": "PBKDF2-HMAC-SHA256",
            "iterations": ENC_ITERATIONS,
            "key_id": ENC_KEY_ID,
            "payload_field": "p",
            "payload_base64_chars": payload_chars,
            "note": (
                "The key is compiled into the APK. This hides the config from "
                "casual scraping; it is not a secret boundary."
            ),
        },
        "counts": {
            "settings": len(config),
            "placements": len(placements),
            "ad_units": sum(
                len(value) if isinstance(value, list) else 1
                for value in ad_units.values()
            ),
            "ad_unit_pools": len(pools),
            "launch_chain": config.get("aggressive_launch_chain"),
            "home_chain": config.get("aggressive_home_chain"),
        },
        "documents": {
            override: _document_meta(
                OVERRIDE_COLLECTION,
                OVERRIDE_DOCUMENT,
                (
                    "AUTHORITATIVE console-editable config. The app reads this "
                    "first; every plaintext field here overrides the encrypted "
                    "baseline. Edit ad_units, placements and all flags here."
                ),
                config,
                encrypted=False,
                layout="plaintext fields (console-editable, read first)",
            ),
            live: _document_meta(
                LIVE_COLLECTION,
                LIVE_DOCUMENT,
                (
                    "Encrypted build-time baseline (`p`). Used only when the "
                    "override document is missing."
                ),
                config,
                encrypted=True,
                layout="compact (single `p` field)",
            ),
            compat: _document_meta(
                COMPAT_COLLECTION,
                COMPAT_DOCUMENT,
                "Compatibility mirror for v2.0/v2.1 APKs that read the old path.",
                config,
                encrypted=True,
                layout="compact (single `p` field)",
            ),
            legacy_v2: _document_meta(
                LIVE_COLLECTION,
                LEGACY_V2_DOCUMENT,
                "v2.0 envelope layout, kept for reference and rollback.",
                config,
                encrypted=True,
                layout="legacy (metadata + enc_payload)",
            ),
            plaintext: _document_meta(
                LIVE_COLLECTION,
                PLAINTEXT_FALLBACK_DOCUMENT,
                (
                    "Console-editable plaintext fallback. Edit here to change "
                    "ads without running the seeder."
                ),
                config,
                encrypted=False,
                layout="plaintext fields",
            ),
            v1: {
                "collection": LEGACY_COLLECTION,
                "document": LEGACY_DOCUMENT,
                "purpose": (
                    "Original v1 plaintext document, used only by the v1 build "
                    "and as the last fallback. Counts are not shown because it "
                    "is managed separately."
                ),
                "encrypted": False,
                "layout": "plaintext fields (v1 schema)",
                "updated_at": utc_now(),
            },
        },
        "related_collections": {
            OVERRIDE_COLLECTION: (
                "Authoritative plaintext config, read first by the app."
            ),
            MANIFEST_COLLECTION: "This catalog and one metadata doc per config.",
            EXAMPLES_COLLECTION: "Copy-paste examples for pools and chains.",
        },
    }


def build_examples(config: dict) -> dict[str, dict]:
    """Copy-paste examples for the two places that accept ad unit ids.

    The first entry of each pool is the Google demo unit already in the seed;
    the second is a placeholder you replace with your own unit. Both demo ids
    and ``ca-app-pub-<16 digits>/<10 digits>`` production ids are accepted.
    """
    units = config.get("ad_units") or {}
    pools: dict[str, list[str]] = {}
    for index, (key, value) in enumerate(units.items(), start=1):
        if isinstance(value, list) and value:
            first = value[0]
            second = value[1] if len(value) > 1 else None
        else:
            first = value
            second = None
        pools[key] = [
            first,
            second or f"ca-app-pub-3940256099942544/{index:010d}",
        ]

    return {
        "ad_unit_pools": {
            "title": "Ad-unit pools — every configured format key",
            "where": (
                "Paste this object as the top-level `ad_units` field of the "
                "live config (firestore/ad_config_v2.json), then reseed. "
                "Do not paste it as a whole document."
            ),
            "ad_units": pools,
            "placement_override": {
                "home.banner": {
                    "enabled": True,
                    "format": "banner_adaptive",
                    "ad_unit": [
                        "/21775744923/example/adaptive-banner",
                        "/21775744923/example/fixed-size-banner",
                    ],
                    "position": "inline",
                },
                "launcher.drawer.native": {
                    "enabled": True,
                    "format": "native",
                    "ad_unit": "/21775744923/example/native",
                    "position": "bottom",
                },
            },
            "fallback_order": [
                "1. placements.<slot>.ad_unit — that one slot's own pool",
                "2. ad_units.<format> — the shared pool for the format",
                "3. --dart-define production unit (ADMOB_*)",
                "4. Google demo unit baked into the APK",
            ],
            "notes": [
                "A list is a pool; a string is a single unit.",
                "One unit is chosen per app session (sticky), and the starting "
                "position rotates per install so reporting stays readable.",
                "Failover happens inside one load: if unit 1 fails, the same "
                "load immediately asks unit 2, then unit 3, and so on.",
                "A failure does not bench a unit. The next fresh request starts "
                "again from the session pick, so a unit that failed once (a "
                "network blip, a fill timeout) gets another chance.",
                "A slot pool is tried first and the format pool is the next "
                "tier, so a slot with dead units still serves an ad.",
                "Widgets try at most 3 candidates per slot per load; the "
                "full-screen controller retries at most 3 times per format, "
                "then a later request starts the pool again.",
                "Pools are failover, not multiplication: one impression goes "
                "to one unit.",
                "Ids must be ca-app-pub-<16 digits>/<10 digits>, an Ad Manager "
                "demo id such as /21775744923/example/rewarded, or a partner "
                "id such as /21753324030,23396757015/package_FormalName. "
                "Other shapes are silently ignored.",
            ],
        },
        "fullscreen_chains": {
            "title": "Full-screen failover chains",
            "description": (
                "The controller tries each format in order and shows the first "
                "one with a loaded ad."
            ),
            "aggressive_launch_chain": config.get(
                "aggressive_launch_chain",
                ["app_open", "interstitial", "rewarded", "rewarded_interstitial"],
            ),
            "aggressive_home_chain": config.get(
                "aggressive_home_chain",
                ["rewarded", "rewarded_interstitial", "interstitial", "app_open"],
            ),
            "notes": [
                "Allowed formats: app_open, interstitial, rewarded, "
                "rewarded_interstitial.",
                "The id per format comes from ad_units.<format>; the chain only "
                "decides the order.",
                "placements.aggressive.app_launch.ad_unit overrides both "
                "app_open and interstitial in the launch chain.",
                "placements.aggressive.home_reward.ad_unit overrides both "
                "rewarded and rewarded_interstitial in the home chain.",
                "Leave those two ad_unit fields empty to give each format its "
                "own ids.",
                "The legacy aggressive_launch_format/home_format still work; "
                "`alternate` swaps the first two formats.",
            ],
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "--project", default=os.environ.get("FIREBASE_PROJECT", DEFAULT_PROJECT)
    )
    parser.add_argument("--config", default=str(CONFIG_FILE))
    parser.add_argument(
        "--collection",
        default=None,
        help=(
            "Write/read one collection instead of the full named bundle "
            f"(default bundle; single-doc default: {LIVE_COLLECTION})."
        ),
    )
    parser.add_argument(
        "--document",
        default=None,
        help=(
            "Write/read one document instead of the full named bundle "
            f"(single-doc default: {LIVE_DOCUMENT})."
        ),
    )
    parser.add_argument(
        "--plaintext",
        action="store_true",
        help="Write plaintext fields instead of the AES-256-GCM envelope.",
    )
    parser.add_argument(
        "--legacy-envelope",
        action="store_true",
        help=(
            "Write the older v2 layout (plaintext metadata plus enc_payload) "
            "instead of the default single opaque 'p' field."
        ),
    )
    parser.add_argument(
        "--set-ads",
        choices=("true", "false"),
        help=(
            "Set the plaintext top-level `ads_enabled` BOOLEAN on the live "
            "document. It overrides the encrypted value and can be flipped "
            "directly in the Firebase console. Uses an update mask so the "
            "encrypted `p` field is preserved."
        ),
    )
    parser.add_argument(
        "--get", action="store_true", help="Read, decrypt, and print the document."
    )
    parser.add_argument(
        "--raw",
        action="store_true",
        help="With --get, print the Firestore-encoded fields without decrypting.",
    )
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    token = access_token()

    if args.set_ads is not None:
        collection = args.collection or LIVE_COLLECTION
        document = args.document or LIVE_DOCUMENT
        value = args.set_ads == "true"
        if args.dry_run:
            print(
                f"Dry run: would set {collection}/{document}.ads_enabled = "
                f"{str(value).lower()} (other fields preserved)."
            )
            return 0
        ok, message = set_boolean_field(
            args.project, token, collection, document, "ads_enabled", value
        )
        print(message)
        return 0 if ok else 1

    if args.get:
        collection = args.collection or LIVE_COLLECTION
        document = args.document or LIVE_DOCUMENT
        url = document_url(args.project, collection, document)
        status, payload = request_json(url, token, method="GET")
        if status == 404:
            print(f"Document {collection}/{document} not found (404).")
            return 1
        if status != 200:
            print(f"GET failed (HTTP {status}): {payload}")
            return 1
        fields = payload.get("fields", {})
        if args.raw:
            print(json.dumps(fields, indent=2))
            return 0
        values = fields_to_dict(fields)
        body = values.get("p")
        if not isinstance(body, str):
            body = values.get("enc_payload")
        if isinstance(body, str):
            clear = decrypt_payload(body)
            print(
                f"# decrypted {collection}/{document} "
                f"({clear.get('enc_algo', ENC_ALGORITHM)}, "
                f"key_id={clear.get('key_id', ENC_KEY_ID)}, "
                f"{clear.get('enc_iterations', ENC_ITERATIONS)} PBKDF2 rounds, "
                f"{'compact' if 'p' in values else 'legacy-envelope'})"
            )
            unwrapped = unwrap_config(clear)
            override = values.get("ads_enabled")
            if isinstance(override, bool):
                print(
                    f"# CONSOLE OVERRIDE ads_enabled={str(override).lower()} "
                    f"wins over encrypted "
                    f"ads_enabled={str(unwrapped.get('ads_enabled')).lower()}"
                )
            print(json.dumps(unwrapped, indent=2))
        else:
            print(
                f"# {collection}/{document} is plaintext "
                f"({len(values)} fields)"
            )
            print(json.dumps(values, indent=2))
        return 0

    config = json.loads(Path(args.config).read_text(encoding="utf-8"))

    single = bool(
        args.collection or args.document or args.plaintext or args.legacy_envelope
    )
    if single:
        collection = args.collection or LIVE_COLLECTION
        document = args.document or LIVE_DOCUMENT
        if args.plaintext:
            values = config
            label = "plaintext"
        else:
            values = encrypt_config(config, compact=not args.legacy_envelope)
            label = (
                f"{ENC_ALGORITHM} encrypted, "
                f"{'compact single-field' if not args.legacy_envelope else 'legacy envelope'}"
            )
        if args.dry_run:
            print(
                f"Dry run: would write {collection}/{document} "
                f"({len(values)} fields, {label})."
            )
            return 0
        ok, message = write_document(
            args.project, token, collection, document, values
        )
        print(message)
        return 0 if ok else 1

    # Full named bundle: config documents + catalog + examples.
    compact = encrypt_config(config, compact=True)
    legacy = encrypt_config(config, compact=False)
    payload_chars = len(compact["p"])
    print(
        f"Encrypted {len(config)} config fields into {payload_chars} base64 "
        f"chars (key_id={ENC_KEY_ID}, {ENC_ITERATIONS} PBKDF2 rounds)."
    )

    writes: list[tuple[str, str, dict, str]] = [
        (
            LIVE_COLLECTION,
            LIVE_DOCUMENT,
            compact,
            "live encrypted config (single `p`)",
        ),
        (
            COMPAT_COLLECTION,
            COMPAT_DOCUMENT,
            compact,
            "compatibility mirror (single `p`)",
        ),
        (
            LIVE_COLLECTION,
            LEGACY_V2_DOCUMENT,
            legacy,
            "v2.0 envelope (reference)",
        ),
        (
            LIVE_COLLECTION,
            PLAINTEXT_FALLBACK_DOCUMENT,
            config,
            "plaintext fallback",
        ),
        (
            EXAMPLES_COLLECTION,
            "ad_unit_pools",
            build_examples(config)["ad_unit_pools"],
            "pool example",
        ),
        (
            EXAMPLES_COLLECTION,
            "fullscreen_chains",
            build_examples(config)["fullscreen_chains"],
            "chain example",
        ),
    ]

    manifest = build_manifest(args.project, config, payload_chars)
    writes.append((MANIFEST_COLLECTION, "index", manifest, "catalog index"))
    for path, meta in manifest["documents"].items():
        collection, document = path.split("/", 1)
        writes.append(
            (MANIFEST_COLLECTION, document, meta, f"metadata for {path}")
        )

    if args.dry_run:
        for collection, document, values, label in writes:
            print(
                f"Dry run: would write {collection}/{document} "
                f"({len(values)} fields, {label})."
            )
        return 0

    failed = False
    for collection, document, values, label in writes:
        ok, message = write_document(
            args.project, token, collection, document, values
        )
        print(f"  {message} — {label}")
        failed = failed or not ok
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
