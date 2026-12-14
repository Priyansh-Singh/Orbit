#!/bin/bash
# Runs the in-app sync self-test in the simulator booted by sim_screenshots.sh:
# two simulated devices share a folder, edit while apart, sync, and must end up identical.
set -uo pipefail
UDID=$(cat /tmp/orbit_sim_udid)
BID=$(cat /tmp/orbit_sim_bid)
OUT="${1:-shots}/sync-selftest.txt"
mkdir -p "$(dirname "$OUT")"
: > "$OUT"

xcrun simctl terminate "$UDID" "$BID" >/dev/null 2>&1
xcrun simctl launch --console-pty "$UDID" "$BID" -demoScreen sync-selftest > "$OUT" 2>&1 &
PID=$!
for _ in $(seq 1 120); do
  grep -q "SYNCTEST DONE" "$OUT" 2>/dev/null && break
  kill -0 "$PID" 2>/dev/null || break
  sleep 1
done
sleep 1
kill "$PID" 2>/dev/null

grep "SYNCTEST" "$OUT" || cat "$OUT"
grep -q "SYNCTEST DONE fail=0" "$OUT"
