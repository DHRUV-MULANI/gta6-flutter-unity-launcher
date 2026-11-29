#!/usr/bin/env python3
"""Seed the console-editable plaintext override docs for GTA 6.

Sources live in firestore/overrides/*.json. Each file name maps to a
Firestore document:

  live_config.json                      -> adfarm_override/live_config
  ads_v510_controls.json                -> adfarm_ads_override/v510_controls
  resume_v502_chain.json                -> adfarm_resume_override/v502_chain
  onboarding_v511_overview_controls.json -> adfarm_onboarding_ads/v511_overview_controls
  launcher_ui_main.json                 -> launcher_ui_config/main

Read-only on secrets: reuses the Firebase CLI login token, never prints it.
"""
import argparse
import json
import sys
from pathlib import Path

from seed_firestore import access_token, request_json, document_url

ROOT = Path(__file__).resolve().parents[1]
OVERRIDES = ROOT / "firestore" / "overrides"
PROJECT = "gta6-ready-now-k9m3p7"

MAP = {
    "live_config.json": ("adfarm_override", "live_config"),
    "ads_v510_controls.json": ("adfarm_ads_override", "v510_controls"),
    "resume_v502_chain.json": ("adfarm_resume_override", "v502_chain"),
    "onboarding_v511_overview_controls.json": (
        "adfarm_onboarding_ads",
        "v511_overview_controls",
    ),
    "launcher_ui_main.json": ("launcher_ui_config", "main"),
}


def fvalue(value):
    if isinstance(value, bool):
        return {"booleanValue": value}
    if isinstance(value, int):
        return {"integerValue": str(value)}
    if isinstance(value, float):
        return {"doubleValue": value}
    if isinstance(value, str):
        return {"stringValue": value}
    if isinstance(value, list):
        return {"arrayValue": {"values": [fvalue(v) for v in value]}}
    if isinstance(value, dict):
        return {
            "mapValue": {
                "fields": {str(k): fvalue(v) for k, v in value.items()}
            }
        }
    if value is None:
        return {"nullValue": None}
    raise TypeError(f"unsupported value type: {type(value)!r}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", default=PROJECT)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    token = access_token()
    failed = False
    for filename, (collection, document) in MAP.items():
        payload = json.loads((OVERRIDES / filename).read_text(encoding="utf-8"))
        fields = {k: fvalue(v) for k, v in payload.items()}
        path = f"{collection}/{document}"
        if args.dry_run:
            print(f"Dry run: would write {path} ({len(fields)} fields).")
            continue
        url = document_url(args.project, collection, document)
        mask = "&".join(f"updateMask.fieldPaths={k}" for k in fields)
        status, body = request_json(
            f"{url}?{mask}", token, method="PATCH", body={"fields": fields}
        )
        if status in (200, 201):
            print(f"seeded {path} ({len(fields)} fields)")
        else:
            print(f"FAILED {path}: HTTP {status} {str(body)[:300]}")
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
