#!/bin/bash
# Rebuilds the connection library of the Android version, native/, into
# android/app/src/main/jniLibs. Only needed after changing native/ or the
# versions of what it is made of: the results are kept with the sources, so
# that `flutter run` works without this.
#
# Needs Docker, Flutter and an Android NDK (newest one of the SDK, or set NDK).
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
cache=$root/build/desktop-cache
flutter=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
pub=${PUB_CACHE:-$HOME/.pub-cache}
sdk=${ANDROID_HOME:-$HOME/Android/Sdk}
NDK=${NDK:-$(ls -d "$sdk"/ndk/* | sort -V | tail -1)}
mounts=(-v "$NDK:$NDK:ro" -e NDK="$NDK")
mkdir -p "$cache/src"

. tool/desktop/common.sh

for abi in arm64-v8a armeabi-v7a x86_64; do
  say "Android $abi"
  inside warhouse-build tool/desktop/build_native.sh "android-$abi"
  mkdir -p "android/app/src/main/jniLibs/$abi"
  cp "$cache/native/android-$abi/libwarhouse_native.so" "android/app/src/main/jniLibs/$abi/"
done
cp "$cache/native/android-arm64-v8a/LICENSES.txt" assets/licenses/native.txt
ls -l android/app/src/main/jniLibs/*
