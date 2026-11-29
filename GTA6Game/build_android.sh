#!/usr/bin/env bash
# One-shot Unity 6 Android build for GTA 6.
# Usage: bash build_android.sh [extra Unity CLI args]
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
EDITOR="${UNITY_EDITOR:-$HOME/Unity/Hub/Editor/6000.0.58f2/Editor/Unity}"
COMPAT_DIR="/tmp/opencode/unity-compat"
WORK_DIR="/tmp/opencode/unity-compat-download"

if [[ ! -x "$EDITOR" ]]; then
  echo "Unity editor not found at $EDITOR" >&2
  echo "Install with: unity install 6000.0.58f2 -m android --child-modules" >&2
  exit 1
fi

# Unity's Linux editor and Android NDK link against Ubuntu's libxml2.so.2 and
# ICU 74. Arch ships newer SONAMEs; stage the real Ubuntu libraries locally so
# both the Editor and Burst's ld.lld resolve them without warnings.
mkdir -p "$COMPAT_DIR" "$WORK_DIR"
fetch_deb() {
  local url="$1" name="$2" extract="$3"
  mkdir -p "$extract"
  if [[ ! -f "$WORK_DIR/$name" ]]; then
    curl -fsSL --max-time 300 -o "$WORK_DIR/$name" "$url"
  fi
  if [[ ! -f "$extract/data.tar.zst" ]]; then
    (cd "$extract" && ar x "$WORK_DIR/$name")
  fi
  if [[ ! -d "$extract/usr" ]]; then
    (cd "$extract" && tar --use-compress-program=unzstd -xf data.tar.zst)
  fi
}

if [[ ! -f "$COMPAT_DIR/libxml2.so.2" ]]; then
  fetch_deb \
    'https://archive.ubuntu.com/ubuntu/pool/main/libx/libxml2/libxml2_2.9.14+dfsg-1.3ubuntu3.10_amd64.deb' \
    'libxml2.deb' "$WORK_DIR/libxml2-extract"
  cp -f "$WORK_DIR/libxml2-extract/usr/lib/x86_64-linux-gnu/libxml2.so.2.9.14" \
    "$COMPAT_DIR/libxml2.so.2"
fi

for lib in libicuuc.so.74 libicui18n.so.74 libicudata.so.74 libicuio.so.74; do
  if [[ ! -f "$COMPAT_DIR/$lib" ]]; then
    fetch_deb \
      'https://archive.ubuntu.com/ubuntu/pool/main/i/icu/libicu74_74.2-1ubuntu3.1_amd64.deb' \
      'libicu74.deb' "$WORK_DIR/libicu74-extract"
    cp -Lf "$WORK_DIR/libicu74-extract/usr/lib/x86_64-linux-gnu/$lib" \
      "$COMPAT_DIR/$lib"
  fi
done

export LD_LIBRARY_PATH="$COMPAT_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

cd "$PROJECT_DIR"
exec "$EDITOR" -batchmode -quit -acceptLicense -buildTarget Android \
  -projectPath "$PROJECT_DIR" \
  -executeMethod GTA6.Editor.BuildGta6.BuildAndroid \
  "$@"
