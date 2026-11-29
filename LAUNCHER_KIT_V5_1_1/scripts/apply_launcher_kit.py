#!/usr/bin/env python3
"""Apply LAUNCHER_KIT_V5_1_1 to an existing Flutter Android app folder.

Usage:
  python3 LAUNCHER_KIT_V5_1_1/scripts/apply_launcher_kit.py \
      --target . \
      --config LAUNCHER_KIT_V5_1_1/config.env

Modes:
  default          merge/examples -> .launcher-kit-proposed (never overwrite)
  --new-app        install merge/examples over fresh Flutter scaffold (backup)
  --force          install merge/examples over existing host files (backup)
  --allow-placeholders  allow unfilled config.env (diagnostic scaffold only)

Firebase files (google-services.json, firebase_options.dart) are never
overwritten. They must be regenerated for the new package ID.
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import shutil
import sys
from pathlib import Path

KIT_ROOT = Path(__file__).resolve().parent.parent
DROPIN = KIT_ROOT / "dropin"
MERGE = KIT_ROOT / "merge"

OLD_KOTLIN_PATH = "android/app/src/main/kotlin/launcher_kit_sources/"
NEW_KOTLIN_PATH = "android/app/src/main/kotlin/{kotlin_path}/"

REQUIRED = [
    "APP_NAME",
    "APP_LABEL_LOCKED",
    "APP_LABEL_UNLOCKED",
    "PACKAGE_ID",
    "FIREBASE_PROJECT",
    "FIREBASE_PROJECT_NUMBER",
    "FIREBASE_ANDROID_APP_ID",
    "ADMOB_APP_ID",
    "AD_UNIT_BANNER",
    "AD_UNIT_INTERSTITIAL",
    "AD_UNIT_REWARDED",
    "AD_UNIT_APP_OPEN",
    "AD_UNIT_NATIVE",
    "ENC_KEY_ID",
    "ENC_PASSPHRASE",
    "ENC_SALT",
    "ENC_ITERATIONS",
]

EXAMPLE_EXACT_VALUES = {
    "APP_NAME": {"My Launcher"},
    "PACKAGE_ID": {"com.example.mylauncher"},
    "KOTLIN_PACKAGE": {"com.example.mylauncher"},
    "CHANNEL_NAME": {"com.example.mylauncher/platform"},
    "FIREBASE_PROJECT": {"my-firebase-project"},
    "FIREBASE_PROJECT_NUMBER": {"000000000000"},
    "FIREBASE_ANDROID_APP_ID": {"1:000000000000:android:0000000000000000000000"},
    "ENC_KEY_ID": {"mylauncher-key-1"},
    "ENC_PASSPHRASE": {"replace-with-generated-passphrase"},
    "ENC_SALT": {"replace-with-generated-salt"},
}

# Blank ad IDs are intentional in a clean export. Google's public test IDs let
# the app build and be exercised without copying any source-app identifiers.
TEST_ADS = {
    "ADMOB_APP_ID": "ca-app-pub-3940256099942544~3347511713",
    "AD_UNIT_BANNER": "ca-app-pub-3940256099942544/6300978111",
    "AD_UNIT_BANNER_ADAPTIVE": "ca-app-pub-3940256099942544/9214589741",
    "AD_UNIT_BANNER_INLINE": "ca-app-pub-3940256099942544/9214589741",
    "AD_UNIT_INTERSTITIAL": "ca-app-pub-3940256099942544/1033173712",
    "AD_UNIT_REWARDED": "ca-app-pub-3940256099942544/5224354917",
    "AD_UNIT_REWARDED_INTERSTITIAL": "ca-app-pub-3940256099942544/5354046379",
    "AD_UNIT_APP_OPEN": "ca-app-pub-3940256099942544/9257395921",
    "AD_UNIT_NATIVE": "ca-app-pub-3940256099942544/2247696110",
    "AD_UNIT_NATIVE_VIDEO": "ca-app-pub-3940256099942544/1044960115",
    "AD_UNIT_PICTURE_IN_PICTURE": "ca-app-pub-3940256099942544/9657123429",
}

PLACEHOLDER_RE = re.compile(r"__[A-Z0-9_]+__")


def fail(message: str) -> "NoReturn":  # type: ignore[valid-type]
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(2)


def read_env(path: Path) -> dict[str, str]:
    if not path.is_file():
        fail(f"config file not found: {path}. Copy config.env.example to config.env and fill it.")
    values: dict[str, str] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[7:].strip()
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            value = value[1:-1]
        values[key] = value
    return values


def looks_unfilled(value: str) -> bool:
    s = value.strip()
    if not s:
        return False
    if "XXXX" in s or "xxxx" in s:
        return True
    low = s.lower()
    if low.startswith("replace-with") or low.startswith("your-") or low.startswith("change-"):
        return True
    if s == "000000000000":
        return True
    return False


def validate_config(cfg: dict[str, str], allow_placeholders: bool) -> None:
    if allow_placeholders:
        return
    missing = [
        key
        for key in REQUIRED
        if key not in TEST_ADS and not cfg.get(key, "").strip()
    ]
    if missing:
        fail("config.env is missing required values: " + ", ".join(missing))

    bad: list[str] = []
    for key, forbidden in EXAMPLE_EXACT_VALUES.items():
        value = cfg.get(key, "").strip()
        if value in forbidden:
            bad.append(f"{key}={value!r}")
    for key, value in cfg.items():
        if value and looks_unfilled(value):
            bad.append(f"{key}={value!r}")
    if bad:
        unique_bad = sorted(set(bad))
        fail(
            "config.env still has example/placeholder values: "
            + ", ".join(unique_bad)
            + "\nFix them, or pass --allow-placeholders only for a scaffold."
        )


def build_replacements(cfg: dict[str, str]) -> tuple[dict[str, str], dict[str, str]]:
    kotlin = cfg.get("KOTLIN_PACKAGE", "").strip() or cfg["PACKAGE_ID"].strip()
    channel = cfg.get("CHANNEL_NAME", "").strip() or f"{kotlin}/platform"
    database = cfg.get("FIREBASE_DATABASE_ID", "").strip() or "default"

    def ad(key: str) -> str:
        return cfg.get(key, "").strip() or TEST_ADS[key]

    admob_app_id = ad("ADMOB_APP_ID")
    banner = ad("AD_UNIT_BANNER")
    publisher = cfg.get("AD_UNIT_PUBLISHER_ID", "").strip() or banner.split("/")[0]
    pool_base = cfg.get("AD_UNIT_POOL_BASE", "").strip() or banner

    effective = dict(cfg)
    effective.update({key: ad(key) for key in TEST_ADS})
    effective["KOTLIN_PACKAGE"] = kotlin
    effective["CHANNEL_NAME"] = channel
    effective["FIREBASE_DATABASE_ID"] = database
    effective["AD_UNIT_PUBLISHER_ID"] = publisher
    effective["AD_UNIT_POOL_BASE"] = pool_base

    repl = {
        "__APP_NAME__": cfg["APP_NAME"].strip(),
        "__APP_LABEL_LOCKED__": cfg["APP_LABEL_LOCKED"].strip(),
        "__APP_LABEL_UNLOCKED__": cfg["APP_LABEL_UNLOCKED"].strip(),
        "__PACKAGE_ID__": cfg["PACKAGE_ID"].strip(),
        "__KOTLIN_PACKAGE__": kotlin,
        "__CHANNEL_NAME__": channel,
        "__FIREBASE_PROJECT__": cfg["FIREBASE_PROJECT"].strip(),
        "__FIREBASE_PROJECT_NUMBER__": cfg["FIREBASE_PROJECT_NUMBER"].strip(),
        "__FIREBASE_ANDROID_APP_ID__": cfg["FIREBASE_ANDROID_APP_ID"].strip(),
        "__PROJECT_NUMBER__": cfg["FIREBASE_PROJECT_NUMBER"].strip(),
        "__FIREBASE_DATABASE_ID__": database,
        "__ADMOB_APP_ID__": admob_app_id,
        "__AD_UNIT_BANNER__": banner,
        "__AD_UNIT_BANNER_ADAPTIVE__": ad("AD_UNIT_BANNER_ADAPTIVE"),
        "__AD_UNIT_BANNER_INLINE__": ad("AD_UNIT_BANNER_INLINE"),
        "__AD_UNIT_INTERSTITIAL__": ad("AD_UNIT_INTERSTITIAL"),
        "__AD_UNIT_REWARDED__": ad("AD_UNIT_REWARDED"),
        "__AD_UNIT_REWARDED_INTERSTITIAL__": ad("AD_UNIT_REWARDED_INTERSTITIAL"),
        "__AD_UNIT_APP_OPEN__": ad("AD_UNIT_APP_OPEN"),
        "__AD_UNIT_NATIVE__": ad("AD_UNIT_NATIVE"),
        "__AD_UNIT_NATIVE_VIDEO__": ad("AD_UNIT_NATIVE_VIDEO"),
        "__AD_UNIT_PICTURE_IN_PICTURE__": ad("AD_UNIT_PICTURE_IN_PICTURE"),
        "__AD_UNIT_PUBLISHER_ID__": publisher,
        "__AD_UNIT_POOL_BASE__": pool_base,
        "__AD_UNIT_ID__": pool_base,
        "__KEY_ID__": cfg["ENC_KEY_ID"].strip(),
        "__PASSPHRASE__": cfg["ENC_PASSPHRASE"].strip(),
        "__SALT__": cfg["ENC_SALT"].strip(),
        "__ITERATIONS__": cfg["ENC_ITERATIONS"].strip(),
    }
    return repl, effective


def render_bytes(data: bytes, repl: dict[str, str]) -> tuple[bytes, bool]:
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return data, False
    new = text
    for token in sorted(repl, key=len, reverse=True):
        new = new.replace(token, repl[token])
    return new.encode("utf-8"), True


def leftover_tokens(data: bytes, repl: dict[str, str]) -> list[str]:
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return []
    known = set(repl)
    return sorted({m for m in PLACEHOLDER_RE.findall(text) if m in known})


def map_dropin_target(rel: str, kotlin_path: str) -> str:
    if rel.startswith(OLD_KOTLIN_PATH):
        return NEW_KOTLIN_PATH.format(kotlin_path=kotlin_path) + rel[len(OLD_KOTLIN_PATH) :]
    return rel


def map_merge_target(rel: str) -> tuple[str, str]:
    if rel.endswith(".example"):
        return rel[: -len(".example")], "merge-example"
    if rel.endswith(".PLACEHOLDER"):
        return rel[: -len(".PLACEHOLDER")], "merge-placeholder"
    return rel, "merge-example"


def build_plan(
    target: Path,
    repl: dict[str, str],
    effective: dict[str, str],
    allow_placeholders: bool,
) -> tuple[list[dict], list[str]]:
    plan: list[dict] = []
    errors: list[str] = []
    kotlin_path = effective["KOTLIN_PACKAGE"].replace(".", "/")

    for src in sorted(p for p in DROPIN.rglob("*") if p.is_file()):
        rel = src.relative_to(DROPIN).as_posix()
        out_rel = map_dropin_target(rel, kotlin_path)
        data, _ = render_bytes(src.read_bytes(), repl)
        leftovers = leftover_tokens(data, repl)
        if leftovers and not allow_placeholders:
            errors.append(f"dropin/{rel}: unresolved {', '.join(leftovers)}")
            continue
        plan.append(
            {
                "source": f"dropin/{rel}",
                "target": target / out_rel,
                "data": data,
                "mode": "dropin",
            }
        )

    for src in sorted(p for p in MERGE.rglob("*") if p.is_file()):
        rel = src.relative_to(MERGE).as_posix()
        out_rel, mode = map_merge_target(rel)
        data, _ = render_bytes(src.read_bytes(), repl)
        leftovers = leftover_tokens(data, repl)
        if leftovers and not allow_placeholders:
            errors.append(f"merge/{rel}: unresolved {', '.join(leftovers)}")
            continue
        plan.append(
            {
                "source": f"merge/{rel}",
                "target": target / out_rel,
                "data": data,
                "mode": mode,
            }
        )

    stamp = dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    tag = (KIT_ROOT / "SOURCE_TAG.txt").read_text(encoding="utf-8").strip()
    version = (KIT_ROOT / "TEMPLATE_VERSION").read_text(encoding="utf-8").strip()
    metadata = (
        "Generated by LAUNCHER_KIT apply script\n"
        f"Applied at: {stamp}\n"
        f"Target package: {effective['PACKAGE_ID']}\n"
        f"Kotlin package: {effective['KOTLIN_PACKAGE']}\n"
        f"Method channel: {effective['CHANNEL_NAME']}\n"
        f"Template version: {version}\n\n"
        f"{tag}\n"
    ).encode("utf-8")
    for name, data in (
        ("LAUNCHER_KIT_SOURCE_TAG.txt", metadata),
        ("LAUNCHER_TEMPLATE_VERSION.txt", (version + "\n").encode("utf-8")),
    ):
        plan.append(
            {
                "source": "metadata",
                "target": target / name,
                "data": data,
                "mode": "metadata",
            }
        )

    return plan, errors


def execute_plan(target: Path, plan: list[dict], new_app: bool, force: bool) -> dict[str, list[str]]:
    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    backup_root = target / ".launcher_kit_backup" / stamp
    result: dict[str, list[str]] = {
        "copied": [],
        "skipped": [],
        "backed_up": [],
        "proposed": [],
        "kept": [],
    }

    for item in plan:
        dest: Path = item["target"]
        data: bytes = item["data"]
        mode: str = item["mode"]
        dest.parent.mkdir(parents=True, exist_ok=True)

        if not dest.exists():
            dest.write_bytes(data)
            result["copied"].append(str(dest.relative_to(target)))
            continue

        if dest.read_bytes() == data:
            result["skipped"].append(str(dest.relative_to(target)))
            continue

        if mode == "merge-placeholder":
            result["kept"].append(str(dest.relative_to(target)))
            continue

        if mode == "merge-example" and not (new_app or force):
            proposed = dest.with_name(dest.name + ".launcher-kit-proposed")
            proposed.write_bytes(data)
            result["proposed"].append(str(proposed.relative_to(target)))
            continue

        backup = backup_root / dest.relative_to(target)
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(dest, backup)
        result["backed_up"].append(str(backup.relative_to(target)))
        dest.write_bytes(data)
        result["copied"].append(str(dest.relative_to(target)))

    return result


def write_report(target: Path, result: dict[str, list[str]], effective: dict[str, str]) -> None:
    stamp = dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    lines = [
        "LAUNCHER_KIT apply report",
        "========================",
        f"Applied at: {stamp}",
        f"Target package: {effective['PACKAGE_ID']}",
        f"Kotlin package: {effective['KOTLIN_PACKAGE']}",
        f"Method channel: {effective['CHANNEL_NAME']}",
        f"Firebase project: {effective['FIREBASE_PROJECT']}",
        f"Database id: {effective['FIREBASE_DATABASE_ID']}",
        f"Template version: {(KIT_ROOT / 'TEMPLATE_VERSION').read_text(encoding='utf-8').strip()}",
        "",
        f"Copied: {len(result['copied'])}",
        f"Skipped identical: {len(result['skipped'])}",
        f"Backed up: {len(result['backed_up'])}",
        f"Proposed only: {len(result['proposed'])}",
        f"Kept existing Firebase config: {len(result['kept'])}",
        "",
        "Proposed files (review and merge manually):",
    ]
    if result["proposed"]:
        lines.extend(f"  - {p}" for p in result["proposed"])
    else:
        lines.append("  (none)")
    lines.append("")
    lines.append("Backups:")
    if result["backed_up"]:
        lines.extend(f"  - {p}" for p in result["backed_up"])
    else:
        lines.append("  (none)")
    lines.append("")
    lines.append("Firebase files are never overwritten by this script. Regenerate:")
    lines.append("  - android/app/google-services.json")
    lines.append("  - lib/firebase_options.dart")
    lines.append("")
    lines.append("Source provenance is in LAUNCHER_KIT_SOURCE_TAG.txt")
    (target / "LAUNCHER_KIT_APPLY_REPORT.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", default=".", help="target Flutter app root (default: .)")
    parser.add_argument("--config", default=None, help="config.env path (default: <kit>/config.env)")
    parser.add_argument(
        "--new-app",
        action="store_true",
        help="install merge examples over fresh Flutter scaffold files; backups are created",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="install merge examples over existing host files; backups are created",
    )
    parser.add_argument(
        "--allow-placeholders",
        action="store_true",
        help="allow unfilled placeholders (diagnostic scaffold only)",
    )
    parser.add_argument(
        "--allow-non-flutter",
        action="store_true",
        help="do not require pubspec.yaml in the target",
    )
    args = parser.parse_args()

    target = Path(args.target).resolve()
    if not target.is_dir():
        fail(f"target is not a directory: {target}")
    if not args.allow_non_flutter and not (target / "pubspec.yaml").is_file():
        fail(f"target does not look like a Flutter app (missing pubspec.yaml): {target}")

    config_path = Path(args.config).resolve() if args.config else KIT_ROOT / "config.env"
    cfg = read_env(config_path)
    validate_config(cfg, args.allow_placeholders)
    repl, effective = build_replacements(cfg)
    plan, errors = build_plan(target, repl, effective, args.allow_placeholders)

    if errors:
        print("Refusing to write unresolved placeholders:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        raise SystemExit(3)

    result = execute_plan(target, plan, args.new_app, args.force)
    write_report(target, result, effective)

    print(f"Applied launcher kit to {target}")
    print(f"  copied: {len(result['copied'])}")
    print(f"  skipped identical: {len(result['skipped'])}")
    print(f"  backed up: {len(result['backed_up'])}")
    print(f"  proposed only: {len(result['proposed'])}")
    print(f"  kept existing Firebase config: {len(result['kept'])}")
    if result["proposed"]:
        print("\nReview .launcher-kit-proposed files before ignoring them.")
    print("\nNext: regenerate Firebase files, seed Firestore, run flutter analyze, then the device checklist.")


if __name__ == "__main__":
    main()
