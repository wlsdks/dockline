#!/bin/bash
# Runs every test part as its own process, at most 6 at a time.
cd "$(dirname "$0")/.." || exit 1
export GODOT="${GODOT:-godot}"

if [ "$1" = --part ]; then
  if [ "${2%%:*}" = net ]; then
    IFS=: read -r _ lag loss what <<<"$2"
    tests/net.sh "$lag" "$loss" "$OUT/$2.log" $what; code=$?
    grep -qE "SCRIPT ERROR|Parse Error" "$OUT/$2.log" && code=1
    echo $code >"$OUT/$2.code"
    exit 0
  fi
  if [ "$2" = controls ]; then set -- "$2" tests/controls.gd; else set -- "$2" tests/run_tests.gd -- "$2"; fi
  part="$1"; shift
  # a hung part fails instead of blocking the run
  perl -e 'alarm 240; exec @ARGV' "$GODOT" --headless --path "$PROJ" --fixed-fps 60 --script "$@" >"$OUT/$part.log" 2>&1
  code=$?
  grep -qE "SCRIPT ERROR|Parse Error" "$OUT/$part.log" && code=1
  echo $code >"$OUT/$part.code"
  exit 0
fi

export OUT="$(mktemp -d)"
PARTS="${*:-net:0:0 net:45:0.03 net:45:0.03:zombie controls unit world world:station tdm:101 tdm:102 tdm:103:0 tdm:104:2 bomb:201 bomb:202 bomb:203:0 bomb:204:2 tdm:105:1:station tdm:106:2:station bomb:205:1:station bomb:206:2:station zombie:301:0 zombie:302:1:station zombie:303:2}"
errors=$("$GODOT" --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|Parse Error|GDScript::reload")
if [ -n "$errors" ]; then echo "$errors"; echo "FAIL: scripts do not compile"; exit 1; fi
# Simulations are ~3x faster with a small engine thread pool (same results). Set it
# in a throwaway project of symlinks so the game's own settings stay untouched.
export PROJ="$OUT/project"
mkdir "$PROJ"
for f in .godot assets src scenes tests project.godot icon.svg; do ln -s "$PWD/$f" "$PROJ/$f"; done
printf '[threading]\n\nworker_pool/max_threads=2\n' >"$PROJ/override.cfg"
printf '%s\n' $PARTS | xargs -P 6 -I{} "$PWD/tests/run_all.sh" --part {}
bad=0
for p in $PARTS; do
  code=$(cat "$OUT/$p.code" 2>/dev/null || echo 1)
  if [ "$code" = 0 ]; then echo "PASS $p"; else echo "FAIL $p"; bad=1; fi
  grep -vE "^Godot Engine|^$" "$OUT/$p.log"
done
exit $bad
