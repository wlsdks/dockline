#!/bin/bash
# Starts a host and a guest and fails if either does. Usage: net.sh LAG_MS LOSS LOG [zombie]
cd "${PROJ:-$(dirname "$0")/..}" || exit 1
G="${GODOT:-godot}"; D="$(mktemp -d)"
WHAT="$4"
run() { perl -e 'alarm 230; exec @ARGV' "$G" --headless --path . --script tests/net.gd -- "$1" "$D" "$2" "$3" $WHAT >"$D/$1.log" 2>&1; echo $? >"$D/$1.code"; }
run host "$1" "$2" & run guest "$1" "$2" & wait
for r in host guest; do
  echo "[$r]"; cat "$D/$r.log"
done >"$3"
[ "$(cat "$D/host.code")$(cat "$D/guest.code")" = 00 ] && [ "$(grep -c "checks, 0 failed" "$3")" = 2 ]
