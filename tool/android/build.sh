#!/bin/bash
# Builds the Android app into releases/: an .apk for each kind of phone, and the
# .aab that the Play Store wants.
#
#   tool/android/build.sh
#
# Signed with the key in android/key.properties, or with the debug key.
set -euo pipefail
cd "$(dirname "$0")/../.."
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
options=(--release --obfuscate --split-debug-info=build/symbols/android
  --dart-define=WEB_URL="$(tool/web_url.sh)")

flutter build apk "${options[@]}" --split-per-abi
flutter build appbundle "${options[@]}" --target-platform android-arm,android-arm64

mkdir -p releases
out=build/app/outputs
cp $out/flutter-apk/app-arm64-v8a-release.apk "releases/WarHouse-$version-android.apk"
cp $out/flutter-apk/app-armeabi-v7a-release.apk "releases/WarHouse-$version-android-old-32bit.apk"
cp $out/bundle/release/app-release.aab "releases/WarHouse-$version-play-store.aab"
ls -lh releases/*android* releases/*.aab
