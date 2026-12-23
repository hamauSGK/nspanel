#!/bin/sh
# Usage: BERRY=/path/to/berry tests/run.sh
# Works on a copy, because the settings test modifies nspanel_defaults.json.
root=$(cd "$(dirname "$0")/.." && pwd)
berry=${BERRY:-berry}
command -v "$berry" >/dev/null || { echo "Berry not found, set BERRY"; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$root"/tests/*.be "$root/nspanel_lovelace_ui.be" "$root/nspanel_defaults.json" "$tmp"
# map.has() exists only in Tasmota
sed 's/button_states\.has(/button_states.contains(/' "$root/nspanel_custom.be" > "$tmp/nspanel_custom.be"
cd "$tmp" || exit 1
status=0
for t in test_*.be; do
  echo "== $t"
  "$berry" run.be "$t" || status=1
done
exit $status
