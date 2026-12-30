#!/bin/bash
# Makes the installer and the portable version for Windows. Used by build.sh.
set -euo pipefail
version=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$root/build/desktop-cache/work-windows
zip=$root/releases/WarHouse-$version-windows-x64-portable.zip
rm -f "$zip"
(cd "$work" && zip -qr9 "$zip" WarHouse)
makensis -V2 -DVERSION="$version" -DAPP="$work/WarHouse" \
  -DICON="$root/windows/runner/resources/app_icon.ico" \
  -DOUT="$root/releases/WarHouse-$version-windows-x64-setup.exe" \
  "$root/tool/desktop/installer.nsi"
