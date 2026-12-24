#!/bin/sh
# Run every part of tests/run.gd as separate processes. Same checks as running it whole.
# Every file in tests/m3/ is a part of its own, found by itself.
# Fails if any part fails, reports a script error, or never prints its summary.
# JOBS is how many run at once. Each needs up to 0.9 GB, so 8 take about 7 of 16 GB. Use JOBS=6 beside a graphics job.
# Arguments go to run.gd, for example: sh tests/run_parallel.sh --milestone-complete
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d) || exit 1
extra="$*"
export out extra
start=$(date +%s)
# The slowest go first, so that none is left running alone at the end.
slow="third_class guidance_stories sound_set guidance_ways"
parts=""
for n in $slow; do [ -e "tests/m3/$n.gd" ] && parts="$parts m3:$n"; done
parts="$parts journey_rooms journey_visits journey_reopening journey_failures journey_doors m2c rooms travel walk systems core"
for f in tests/m3/*.gd; do
  n=$(basename "$f" .gd)
  case " $slow " in *" $n "*) continue ;; esac
  [ -e "$f" ] && parts="$parts m3:$n"
done
# A fixed step runs walks and timers faster than real time.
printf '%s\n' $parts | xargs -P "${JOBS:-8}" -n 1 sh -c '
  p=$1; only=""
  case $p in m3:*) only="--only=${p#m3:}" ;; esac
  # Sound is mixed in real time, so a file that measures it sets REAL_TIME.
  step="--fixed-fps 60"
  [ -n "$only" ] && grep -q "^const REAL_TIME := true" "tests/m3/${p#m3:}.gd" && step=""
  began=$(date +%s)
  godot --headless $step --script res://tests/run.gd -- --part="${p%%:*}" $only $extra >"$out/$p.log" 2>&1
  echo $? >"$out/$p.exit"
  echo "$(($(date +%s) - began)) $p" >"$out/$p.time"' sh
status=0
for p in $parts; do
  code=$(cat "$out/$p.exit")
  echo "$p: $(grep '=== Summary' "$out/$p.log" || echo 'NO SUMMARY') (exit $code)"
  if [ "$code" != 0 ] || ! grep -q '=== Summary' "$out/$p.log" || grep -q 'SCRIPT ERROR' "$out/$p.log"; then
    status=1
    grep -E 'FAIL|SCRIPT ERROR|Parse Error' "$out/$p.log"
  fi
done
grep -h '^  Milestone 3:' "$out"/*.log
cat "$out"/*.log | awk -v s=$(($(date +%s) - start)) '/=== Summary/ { p += $3; f += $5 } END { printf "TOTAL: %d passed, %d failed, in %d seconds\n", p, f, s }'
echo "Slowest, in seconds: $(sort -rn "$out"/*.time | head -6 | tr "\n" ",")"
echo "Logs: $out"
exit $status
