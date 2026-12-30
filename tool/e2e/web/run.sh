#!/usr/bin/env bash
# Plays the web build in Chrome: single player, and real peer-to-peer games
# between two separate browser contexts through the matchmaking server.
#
#   npm install --prefix DIR puppeteer-core      once, anywhere
#   flutter build web --release --no-web-resources-cdn \
#     --dart-define=SIGNALING_URL=ws://localhost:19555/peerjs -o WEB
#   NODE_PATH=DIR/node_modules WEB=WEB tool/e2e/web/run.sh [TEST...]
#
# Tests: single sideways desktop blackjack online duel truce truceduel council reload link public (needs the internet).
# SHOTS=DIR keeps screenshots, CHROME is the browser to use, and JOBS says how
# many tests run at once (3, each with a browser of its own).
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
port=19555
web=$(realpath "${WEB:-$here/../../../build/web}")
log=$(mktemp)

cd "$here/../../signaling_server"
dart run bin/server.dart --port $port --web "$web" >"$log" 2>&1 &
server=$!
trap 'kill $server 2>/dev/null; rm -f "$log"' EXIT

for _ in $(seq 100); do
  grep -q 'Game on' "$log" && break
  if ! kill -0 $server 2>/dev/null; then
    cat "$log" >&2
    exit 1
  fi
  sleep 0.1
done
APP_URL="http://localhost:$port/" node "$here/run.js" "$@"
