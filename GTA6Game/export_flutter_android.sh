#!/usr/bin/env bash
# Exports the Unity game as android/unityLibrary for the single GTA 6 APK.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
FLUTTER_ANDROID="/home/boss/Works/GTA6/GTA6Launcher/android"
EDITOR="${UNITY_EDITOR:-$HOME/Unity/Hub/Editor/6000.0.58f2/Editor/Unity}"
COMPAT_DIR="/tmp/opencode/unity-compat"
WORK_DIR="/tmp/opencode/unity-compat-download"

if [[ ! -x "$EDITOR" ]]; then
  echo "Unity editor not found at $EDITOR" >&2
  exit 1
fi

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
"$EDITOR" -batchmode -quit -acceptLicense -buildTarget Android \
  -projectPath "$PROJECT_DIR" \
  -executeMethod GTA6.Editor.PrepareFlutterExport.Export \
  -exportPath "$FLUTTER_ANDROID" \
  "$@"

# Unity's exporter still emits a Gradle-8 style IL2CPP task and a global
# -ignorewarnings consumer rule. Both are rejected by the Gradle 9 toolchain
# used by this Flutter project, so normalise the generated library here.
GRADLE="$FLUTTER_ANDROID/unityLibrary/build.gradle"
PROGUARD="$FLUTTER_ANDROID/unityLibrary/proguard-unity.txt"
python3 - "$GRADLE" "$PROGUARD" <<'PY'
import re, sys
gradle, proguard = sys.argv[1], sys.argv[2]
s = open(gradle).read()
start = s.find('def BuildIl2CppImpl(')
end = s.find('\nandroid {', start)
if start != -1 and end != -1:
    s = s[:start] + (
        "// Unity's batch export already produced libil2cpp.so for both ABIs.\n"
        "// Gradle 9 removed Project.exec(), so the IL2CPP recompile hook is a no-op.\n"
    ) + s[end:]
    # Replace the generated doLast body so no missing script method is called.
    s = re.sub(
        r"tasks\.register\('buildIl2Cpp'\)\s*\{.*?\n    \}",
        "tasks.register('buildIl2Cpp') {\n"
        "        doLast {\n"
        "            // Prebuilt binaries are already present in src/main/jniLibs.\n"
        "        }\n"
        "    }",
        s, flags=re.S,
    )
open(gradle, 'w').write(s)
p = open(proguard).read().replace('-ignorewarnings\n', '')
open(proguard, 'w').write(p)
PY

# Because the Gradle hook is now a no-op, generate the IL2CPP libraries once
# here with the same arguments Unity used to pass to Gradle.
WORK="$FLUTTER_ANDROID/unityLibrary"
IL2CPP="$WORK/src/main/Il2CppOutputProject/IL2CPP/build/deploy/il2cpp"
SDK=$(sed -n 's/^sdk.dir=//p' "$FLUTTER_ANDROID/local.properties")
NDK="$SDK/ndk/27.2.12479018"
export ANDROID_SDK_ROOT="$SDK"
mkdir -p "$WORK/symbols/arm64-v8a" "$WORK/symbols/armeabi-v7a"
for pair in 'arm64 arm64-v8a' 'armv7 armeabi-v7a'; do
  set -- $pair
  ARCH=$1
  ABI=$2
  "$IL2CPP" --compile-cpp --platform=Android --architecture="$ARCH" \
    --outputpath="$WORK/src/main/jniLibs/$ABI/libil2cpp.so" \
    --baselib-directory="$WORK/src/main/jniStaticLibs/$ABI" \
    --incremental-g-c-time-slice=3 --configuration=Release \
    --dotnetprofile=unityaot-linux \
    --usymtool-path="$WORK/src/main/Il2CppOutputProject/usymtool" \
    --profiler-report \
    --profiler-output-file="$WORK/build/il2cpp_${ARCH}_Release/il2cpp_conv.traceevents" \
    --print-command-line --static-lib-il2-cpp \
    --data-folder="$WORK/src/main/Il2CppOutputProject/Source/il2cppOutput/data" \
    --generatedcppdir="$WORK/src/main/Il2CppOutputProject/Source/il2cppOutput" \
    --cachedirectory="$WORK/build/il2cpp_${ARCH}_Release/il2cpp_cache" \
    --tool-chain-path="$NDK"
  rm -f "$WORK/src/main/jniLibs/$ABI/libil2cpp.dbg.so"
  if [ -f "$WORK/src/main/jniLibs/$ABI/libil2cpp.sym.so" ]; then
    mv -f "$WORK/src/main/jniLibs/$ABI/libil2cpp.sym.so" "$WORK/symbols/$ABI/libil2cpp.so"
  fi
done
