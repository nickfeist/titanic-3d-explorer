#!/bin/sh
# Run every part of tests/run.gd at the same time. Same checks as running it whole.
# Fails if any part fails, reports a script error, or never prints its summary.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d) || exit 1
parts="core systems walk travel rooms m2c m3 journeys"
for p in $parts; do
  # Journeys are long walks. A fixed step runs them faster than real time.
  [ "$p" = journeys ] && step="--fixed-fps 60" || step=""
  ( godot --headless $step --script res://tests/run.gd -- --part=$p >"$out/$p.log" 2>&1; echo $? >"$out/$p.exit" ) &
done
wait
status=0
for p in $parts; do
  code=$(cat "$out/$p.exit")
  echo "$p: $(grep '=== Summary' "$out/$p.log" || echo 'NO SUMMARY') (exit $code)"
  if [ "$code" != 0 ] || ! grep -q '=== Summary' "$out/$p.log" || grep -q 'SCRIPT ERROR' "$out/$p.log"; then
    status=1
    grep -E 'FAIL|SCRIPT ERROR|Parse Error' "$out/$p.log"
  fi
done
echo "Logs: $out"
exit $status
