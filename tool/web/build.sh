#!/bin/bash
# Builds the website into releases/: a folder, and the same as a .zip.
#
#   tool/web/build.sh
#
# The files work at any address, also in a folder such as
# https://<name>.github.io/<repository>/, and need nothing but a web server.
set -euo pipefail
cd "$(dirname "$0")/../.."
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
url=$(tool/web_url.sh)
site=releases/web

flutter build web --release --no-web-resources-cdn --no-source-maps \
  --dart-define=WEB_URL="$url"

rm -rf "$site"
mkdir -p releases
cp -r build/web "$site"
# Relative, so that the folder can be anywhere.
sed -i 's#<base href="/">#<base href="./">#' "$site/index.html"
grep -q '<base href="./">' "$site/index.html"
# Links shared in chats need the whole address of the picture.
[ -z "$url" ] || sed -i "s#content=\"icons/Icon-512.png\"#content=\"${url}icons/Icon-512.png\"#" "$site/index.html"
# Renderers that this build never asks for, and debug data.
find "$site/canvaskit" -mindepth 1 -maxdepth 1 \
  ! -name canvaskit.js ! -name canvaskit.wasm ! -name chromium -exec rm -r {} +
find "$site" \( -name '*.symbols' -o -name '.last_build_id' \) -delete
# Tells GitHub Pages to serve the files as they are.
touch "$site/.nojekyll"

rm -f "releases/WarHouse-$version-web.zip"
(cd "$site" && zip -qr9 "../WarHouse-$version-web.zip" .)
du -sh "$site" "releases/WarHouse-$version-web.zip"
