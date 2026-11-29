#!/usr/bin/env bash
# v5.0.1 release build: full Dart + Kotlin/Java obfuscation and the next-gen
# Google Mobile Ads SDK so the app ID can be supplied at runtime from Firestore.
set -euo pipefail

export PATH="/home/boss/.local/share/rd-flutter/bin:$PATH"
export ANDROID_HOME="/home/boss/.local/share/rd-android-sdk"

ROOT="$(cd "$(dirname "$0")" && pwd)"
SYMBOLS="${1:-/tmp/opencode/v5_symbols}"

mkdir -p "$SYMBOLS"
cd "$ROOT"
flutter build apk --release --obfuscate --split-debug-info="$SYMBOLS" \
  --dart-define=USE_NEXT_GEN_SDK=true \
  -Pdisable-abi-filtering=true
echo "APK: $ROOT/build/app/outputs/flutter-apk/app-release.apk"
echo "Symbols: $SYMBOLS"
