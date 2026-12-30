#!/bin/bash
# Builds RIFE Kit for Android (arm64), on Linux:
#   ANDROID_HOME=<SDK> ANDROID_NDK=<NDK r29> JAVA_HOME=<JDK 17> tool/build_android.sh <player> [release|debug]
# <player>: the output folder of engine/source/players/mpv/build_android.sh. The engine: `python tools/engine.py get program-android-arm64 program-linux-x64 npm source`;
# with the program for the DSP of a Snapdragon in it, that is used too.
# What goes into web sites comes from web/, built before (`npm run build` there); Node has to be in the PATH.
# RIFE_REPORTS_ADDRESS: where reports go (docs/release.md); without it the app sends none.
# The APK is in build/app/outputs/flutter-apk, signed with the debug key of this computer: for tests, not for others.
set -euo pipefail

player=$(realpath "$1") mode=${2:-release}
app=$(dirname "$(dirname "$(realpath "$0")")")
engine=$app/../engine/program-android-arm64 model=$(realpath "$app/../engine/program-linux-x64/models/rife-4.25-lite-enhanced.gguf")
[ -d "$engine" ] || { echo "the engine is missing: python tools/engine.py get" >&2; exit 1; }
: "${ANDROID_HOME:?}" "${ANDROID_NDK:?}" "${JAVA_HOME:?}"
bin=$(echo "$ANDROID_NDK"/toolchains/llvm/prebuilt/*/bin)
made=$app/build/android
libs=$made/lib/arm64-v8a program=$made/assets/program
rm -rf "$made/lib" "$made/assets"
mkdir -p "$libs" "$program/player/settings" "$program/models"

cp "$engine"/lib/*.so "$libs/"
cp "$player"/lib/arm64-v8a/*.so "$libs/"
"$bin/aarch64-linux-android31-clang" -shared -O2 -Wall -Wextra -Werror -fvisibility=hidden -s -I"$player/include" -o "$libs/libmpv_host.so" \
  "$app/native/mpv_host.c" -L"$libs" -lmpv -lavcodec

# The player for the videos of web pages (MpvClient.kt)
"$bin/aarch64-linux-android31-clang" -shared -O2 -Wall -Wextra -Werror -fvisibility=hidden -s -I"$player/include" -o "$libs/libmpv_client.so" \
  "$app/native/mpv_client.c" -L"$libs" -lmpv -lavcodec

node "$app/../web/webview/build.mjs" "$made/assets/web"

cp "$app/player/mpv.conf" "$program/player/settings/"
cp "$model" "$program/models/"
cp -r "$player/licenses" "$program/"
cp "$engine/LICENSE" "$program/licenses/rife.cpp-LICENSE.txt"
cp "$engine/NOTICE" "$program/licenses/rife.cpp-NOTICE.txt"
cp "$app/../NOTICE" "$program/licenses/rife-kit-NOTICE.txt"

cd "$app"
flutter build apk "--$mode" --target-platform android-arm64 --dart-define=REPORTS="${RIFE_REPORTS_ADDRESS:-}"
