#!/usr/bin/env bash
# Tests finding and joining a Wi-Fi game between two devices, which are two
# isolated network namespaces joined by a virtual cable. Needs Linux with
# unprivileged user namespaces, iproute2 and nftables. No root.
#
#   tool/e2e/lan/two_devices.sh            every way of finding a game
#   tool/e2e/lan/two_devices.sh scan       one of: beacon probe scan all
#
# A guest finds games by hearing the host's beacon, by asking with a broadcast
# probe, and by scanning addresses. A firewall on the guest's side leaves only
# the method under test working, so a pass proves that method by itself.
set -euo pipefail

if [[ "${1:-}" != --inside ]]; then
  here="$(cd "$(dirname "$0")" && pwd)"
  methods=("$@")
  [[ $# -eq 0 ]] && methods=(beacon probe scan all)
  for method in "${methods[@]}"; do
    echo "== $method"
    unshare -Urn "$here/two_devices.sh" --inside "$method"
  done
  exit
fi

method="$2"
cd "$(dirname "$0")/../../.."
work="$(mktemp -d)"
export VR_WORK="$work" VR_METHOD="$method"

# The guest runs here, the host in a second namespace kept open by sleep.
unshare -n sleep 300 &
holder=$!
trap 'kill "$holder" 2>/dev/null || true; rm -rf "$work"' EXIT
sleep 0.3
on_host() { nsenter -t "$holder" -n "$@"; }

ip link set lo up
ip link add guest0 type veth peer name host0
ip link set host0 netns "$holder"
ip addr add 192.168.77.1/24 brd + dev guest0
ip link set guest0 up
ip route add default via 192.168.77.254
on_host ip link set lo up
on_host ip addr add 192.168.77.2/24 brd + dev host0
on_host ip link set host0 up
on_host ip route add default via 192.168.77.254

# Beacons and probes travel to UDP 45454, answers to a probe come back to
# another port, and the scan uses TCP 45455.
block() { nft add rule inet test "$@" drop; }
nft add table inet test
nft add chain inet test in '{ type filter hook input priority 0; }'
nft add chain inet test out '{ type filter hook output priority 0; }'
case "$method" in
  beacon) block out udp dport 45454; block out tcp dport 45455 ;;
  probe) block in udp dport 45454; block out tcp dport 45455 ;;
  scan) block in udp dport 45454; block out udp dport 45454 ;;
  all) ;;
  *) echo "unknown method: $method" >&2; exit 64 ;;
esac

run() {
  flutter test --no-pub --plain-name "$1" tool/e2e/lan/two_devices_test.dart \
    2>&1 | grep -vE 'root|superuser|📎|loading|startup lock|^ *\/?$'
}
export -f run
VR_ROLE=host on_host bash -c 'set -o pipefail; run "the host"' &
host=$!
status=0
VR_ROLE=guest run 'the guest' || status=1
wait "$host" || status=1
exit "$status"
