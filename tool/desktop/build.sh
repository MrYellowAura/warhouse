#!/bin/bash
# Builds War House for desktops into releases/.
#
#   tool/desktop/build.sh [linux] [windows]
#
# Needs Linux, Docker and Flutter. Compilers, packagers and Wine live in two
# Docker images made from the Dockerfile here. Downloads are kept in
# build/desktop-cache.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
cache=$root/build/desktop-cache
targets=${*:-linux windows}
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
flutter=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
engine=$(cat "$flutter/bin/cache/engine.stamp")
pub=${PUB_CACHE:-$HOME/.pub-cache}
mkdir -p "$cache/src" "$cache/engine" releases

url=$(tool/web_url.sh)
mounts=()
. tool/desktop/common.sh

build_linux() {
  say 'Linux'
  inside warhouse-build tool/desktop/build_native.sh linux
  inside warhouse-build "$flutter/bin/flutter" build linux --release --no-pub \
    --obfuscate --split-debug-info=build/symbols/linux --dart-define=WEB_URL="$url"
  inside warhouse-build tool/desktop/package_linux.sh "$version"
}

build_windows() {
  say 'Windows'
  docker build -q --target wine -t warhouse-wine tool/desktop
  local win=$cache/engine/windows work=$cache/work-windows
  if [ "$(cat "$win/stamp" 2>/dev/null)" != "$engine" ]; then
    rm -rf "$win"
    mkdir -p "$win"
    local file from=https://storage.googleapis.com/flutter_infra_release/flutter/$engine
    for file in windows-x64-release/windows-x64-flutter windows-x64/flutter-cpp-client-wrapper \
      windows-x64/artifacts; do
      curl -fsSL "$from/$file.zip" -o "$win/part.zip"
      # The debug engine has a compiler of the same name. Only its data is used.
      case $file in
        */artifacts) unzip -qo "$win/part.zip" icudtl.dat -d "$win" ;;
        *) unzip -qo "$win/part.zip" -x '*.pdb' -d "$win" ;;
      esac
    done
    rm "$win/part.zip"
    echo "$engine" > "$win/stamp"
  fi
  inside warhouse-build tool/desktop/build_native.sh windows
  inside warhouse-build cmake -S tool/desktop/windows_cross -B "$work/runner" -G Ninja \
    -DCMAKE_BUILD_TYPE=MinSizeRel -DENGINE="$win" -DVERSION="$version" \
    -DCMAKE_TOOLCHAIN_FILE="$root/tool/desktop/mingw.cmake"
  inside warhouse-build cmake --build "$work/runner"

  local app=$work/WarHouse
  rm -rf "$app" "$work/flutter"
  mkdir -p "$app/data" build/symbols/windows
  local options=(--no-version-check -dTargetFile=lib/main.dart
    -dBuildMode=release -dTreeShakeIcons=true
    -dDartDefines="$(printf 'WEB_URL=%s' "$url" | base64 -w0)")
  # Asking for the assets of Windows needs Visual Studio. Those of Linux are the
  # same: Flutter treats all desktops alike.
  flutter assemble "${options[@]}" -dTargetPlatform=linux-x64 \
    --output="$work/flutter" copy_flutter_bundle
  test -f "$work/flutter/AssetManifest.bin"
  # The extra setting gives this build a folder of its own, which is then the
  # newest one.
  flutter assemble "${options[@]}" -dTargetPlatform=windows-x64 -dBuildId="$(date +%s)" \
    --output="$work/kernel" kernel_snapshot_program
  local kernel
  kernel=$(ls -td .dart_tool/flutter_build/*/ | head -1)
  mv "$kernel/app.dill" "$work/app.dill"
  rm -r "$kernel"
  # The compiler for Windows is a Windows program. It is the same one that
  # `flutter build windows` starts.
  inside warhouse-wine env WINEPREFIX="$cache/wine" wine "$win/gen_snapshot.exe" --deterministic \
    --snapshot_kind=app-aot-elf --elf="$work/app.so" --strip --obfuscate --dwarf-stack-traces \
    --resolve-dwarf-paths --save-debugging-info="$root/build/symbols/windows/app.symbols" \
    "$work/app.dill"

  cp -r "$work/flutter" "$app/data/flutter_assets"
  cp "$work/app.so" "$win/icudtl.dat" "$app/data/"
  cp "$win/flutter_windows.dll" "$cache/native/windows/warhouse_native.dll" \
    "$cache/native/windows/LICENSES.txt" \
    "$work/runner/WarHouse.exe" "$app/"
  inside warhouse-build tool/desktop/package_windows.sh "$version"
}

flutter pub get
for target in $targets; do "build_$target"; done
say 'Done'
ls -lh releases
