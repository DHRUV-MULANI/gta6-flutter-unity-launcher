#!/usr/bin/env python3
"""AES-256-GCM encrypt/decrypt helper for AD_FARM v2 ``p`` payloads.

Uses the exact algorithm, passphrase, salt, iteration count and envelope that
``lib/config/ad_crypto.dart`` and ``tool/seed_firestore.py`` use, so encrypted
output can be pasted straight into Firestore's ``p`` field.

Usage
-----
  ./tool/adfarm_crypto.py -e "hello world"
  ./tool/adfarm_crypto.py -e firestore/ad_config_v2.json
  ./tool/adfarm_crypto.py -d "<base64 blob>"
  ./tool/adfarm_crypto.py -d /tmp/opencode/user_p_blob.txt
  ./tool/adfarm_crypto.py -d p_blob.txt -o decrypted.txt

Input for -e / -d may be a literal string or a file path (auto-detected).
Prefix with '@' to force file input, e.g. -e @config.json.
Encrypted output goes to stdout and to the output file.
Decrypted plaintext is written to output.txt (or -o PATH).

If -e input is a JSON object, it is wrapped in the app's ad-config envelope so
the result is a valid Firestore ``p`` value. If the input is already a decrypted
envelope (from -d), its ``config`` body is unwrapped first, so encrypting a
decrypted file never produces a double-nested payload.

A -d run also writes a small ``<output>.meta`` sidecar holding the original
nonce and plaintext. If you re-encrypt that same file without editing the
``config`` body, the exact original blob is reproduced byte-for-byte. If you do
edit it, a fresh nonce and timestamp are used, which is required for safety.

Use --text to encrypt raw text instead (the app itself only accepts JSON
envelopes; this CLI can read both).
"""

from __future__ import annotations

import argparse
import base64
import datetime as _dt
import hashlib
import json
import os
import re
import sys
from pathlib import Path

try:
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
except ImportError:  # pragma: no cover - environment guard
    raise SystemExit(
        "Missing dependency. Install it with: pip install cryptography"
    ) from None

# Must match lib/config/ad_crypto.dart and tool/seed_firestore.py.
ALGORITHM = "AES-256-GCM"
KEY_ID = "gta6-key-1"
PASSPHRASE = "9a7be298de8a116c6d395bb9851494198627a9b2350b2a65410132ed4cc939e9"
SALT = b"d553e3a9ad7343c9f92f8596e4236a2e"
ITERATIONS = 120000
NONCE_BYTES = 12
KEY_BYTES = 32
TAG_BYTES = 16


def derive_key() -> bytes:
    kdf = PBKDF2HMAC(
        algorithm=hashes.SHA256(),
        length=KEY_BYTES,
        salt=SALT,
        iterations=ITERATIONS,
    )
    return kdf.derive(PASSPHRASE.encode("utf-8"))


def read_input(argument: str) -> tuple[bytes, str | None]:
    """Return (bytes, source_path). Treat an existing path as a file."""
    forced = argument.startswith("@")
    candidate = argument[1:] if forced else argument
    path = Path(candidate).expanduser()
    try:
        is_file = path.is_file()
    except (OSError, ValueError):
        is_file = False
    if is_file:
        return path.read_bytes(), str(path)
    if forced:
        raise SystemExit(f"file not found: {candidate}")
    return argument.encode("utf-8"), None


def utc_now() -> str:
    return _dt.datetime.now(_dt.timezone.utc).isoformat(timespec="seconds").replace(
        "+00:00", "Z"
    )


def is_ad_envelope(value: object) -> bool:
    return (
        isinstance(value, dict)
        and value.get("schema") == "ad_config.v2"
        and isinstance(value.get("config"), dict)
    )


def _meta_path(path: Path) -> Path:
    return path.with_name(path.name + ".meta")


def save_roundtrip_meta(output: Path, nonce: bytes, clear: bytes) -> None:
    """Remember the exact nonce and plaintext so -e can rebuild the same blob."""
    _meta_path(output).write_text(
        json.dumps(
            {
                "nonce": base64.b64encode(nonce).decode("ascii"),
                "plaintext": base64.b64encode(clear).decode("ascii"),
            }
        ),
        encoding="utf-8",
    )


def load_roundtrip_meta(source: str | None) -> tuple[bytes, bytes] | None:
    if not source:
        return None
    try:
        meta = json.loads(_meta_path(Path(source).expanduser()).read_text(encoding="utf-8"))
        return base64.b64decode(meta["nonce"]), base64.b64decode(meta["plaintext"])
    except (OSError, ValueError, KeyError, TypeError):
        return None


def encrypt(argument: str, *, text_mode: bool) -> tuple[str, str]:
    raw, source = read_input(argument)
    plaintext = raw
    mode = "text"

    if not text_mode:
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            parsed = None
        if isinstance(parsed, dict):
            was_envelope = is_ad_envelope(parsed)
            body = parsed["config"] if was_envelope else parsed
            envelope = {
                "version": 2,
                "schema": "ad_config.v2",
                "updated_at": utc_now(),
                "enc_algo": ALGORITHM,
                "key_id": KEY_ID,
                "enc_iterations": ITERATIONS,
                "config": body,
            }
            plaintext = json.dumps(
                envelope, separators=(",", ":"), sort_keys=True
            ).encode("utf-8")
            mode = "config (envelope unwrapped)" if was_envelope else "config"

    nonce: bytes | None = None
    if not text_mode:
        saved = load_roundtrip_meta(source)
        if saved is not None:
            saved_nonce, saved_clear = saved
            try:
                current_obj = json.loads(plaintext.decode("utf-8"))
                saved_obj = json.loads(saved_clear.decode("utf-8"))
                if is_ad_envelope(current_obj) and is_ad_envelope(saved_obj):
                    if current_obj["config"] == saved_obj["config"]:
                        plaintext = saved_clear
                        nonce = saved_nonce
                        mode += " (byte-exact round trip)"
            except (UnicodeDecodeError, json.JSONDecodeError):
                pass

    if nonce is None:
        nonce = os.urandom(NONCE_BYTES)
    ciphertext = AESGCM(derive_key()).encrypt(nonce, plaintext, None)
    payload = base64.b64encode(nonce + ciphertext).decode("ascii")
    label = f"{mode} from {source}" if source else f"{mode} literal"
    return payload, label


def decrypt(argument: str) -> tuple[str, str, bytes, bytes]:
    raw, source = read_input(argument)
    payload = re.sub(r"\s+", "", raw.decode("utf-8", "replace"))
    try:
        blob = base64.b64decode(payload, validate=True)
    except (ValueError, TypeError) as error:
        raise SystemExit(f"not valid base64: {error}") from None
    if len(blob) <= NONCE_BYTES + TAG_BYTES:
        raise SystemExit("payload is too short to be a valid AES-GCM envelope.")

    nonce, ciphertext = blob[:NONCE_BYTES], blob[NONCE_BYTES:]
    try:
        clear = AESGCM(derive_key()).decrypt(nonce, ciphertext, None)
    except Exception as error:  # InvalidTag and friends
        raise SystemExit(f"decryption failed (wrong key or tampered data): {error}") from None

    text = clear.decode("utf-8")
    try:
        obj = json.loads(text)
        output = json.dumps(obj, indent=2, ensure_ascii=False)
        mode = "config" if isinstance(obj, dict) and "config" in obj else "json"
    except json.JSONDecodeError:
        output = text
        mode = "text"
    label = f"{mode} from {source}" if source else f"{mode} literal"
    return output, label, nonce, clear


def show_info() -> None:
    key = derive_key()
    print(f"algorithm:      {ALGORITHM}")
    print(f"key_id:         {KEY_ID}")
    print(f"key_derivation: PBKDF2-HMAC-SHA256")
    print(f"iterations:     {ITERATIONS}")
    print(f"salt:           {SALT.decode('utf-8')}")
    print(f"nonce_bytes:    {NONCE_BYTES}")
    print(f"key_bytes:      {KEY_BYTES}")
    print(f"key_fingerprint:{hashlib.sha256(key).hexdigest()[:16]}")
    print("passphrase:     <hidden; see lib/config/ad_crypto.dart>")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Encrypt/decrypt AD_FARM AES-256-GCM payloads.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("-e", "--encrypt", metavar="INPUT", help="text or file to encrypt")
    group.add_argument("-d", "--decrypt", metavar="INPUT", help="blob or file to decrypt")
    group.add_argument("--info", action="store_true", help="show crypto parameters")
    parser.add_argument(
        "-o", "--output", default="output.txt", help="result file (default: output.txt)"
    )
    parser.add_argument(
        "--text",
        action="store_true",
        help="encrypt as raw text, without the ad-config JSON envelope",
    )
    args = parser.parse_args()

    if args.info:
        show_info()
        return

    if args.encrypt is not None:
        result, label = encrypt(args.encrypt, text_mode=args.text)
    else:
        result, label, nonce, clear = decrypt(args.decrypt)

    out = Path(args.output).expanduser()
    out.write_text(result.rstrip("\n") + "\n", encoding="utf-8")
    if args.encrypt is None:
        save_roundtrip_meta(out, nonce, clear)
    print(f"[{label}] wrote {len(result.rstrip())} chars to {out}")
    if args.encrypt is not None:
        print(result)
    else:
        print(f"decrypted plaintext is in {out}")


if __name__ == "__main__":
    main()
