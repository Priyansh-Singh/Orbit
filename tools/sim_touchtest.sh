#!/bin/bash
# Touches the tab bar and the top buttons in the simulator that sim_screenshots.sh started, and films it.
# Usage: tools/sim_touchtest.sh <output-folder>
set -uo pipefail
mkdir -p "${1:-shots}"
OUT=$(cd "${1:-shots}" && pwd)
UDID=$(cat /tmp/orbit_sim_udid)
python3 tools/gen_xcodeproj.py --touch-tests || exit 1

xcodebuild build-for-testing -project Orbit.xcodeproj -scheme Orbit -configuration Debug -sdk iphonesimulator \
  -destination "id=$UDID" -derivedDataPath build-sim CODE_SIGNING_ALLOWED=NO -quiet || exit 1

xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/touch.mp4" >/dev/null 2>&1 &
REC=$!
sleep 1
TEST_RUNNER_PICTURES="$OUT" xcodebuild test-without-building -project Orbit.xcodeproj -scheme Orbit -configuration Debug \
  -sdk iphonesimulator -destination "id=$UDID" -derivedDataPath build-sim 2>&1 | tee "$OUT/logs/touch.txt" | grep -E "error:|Test Case|BAR|Executed"
RESULT=${PIPESTATUS[0]}
kill -INT "$REC" 2>/dev/null
# The film is written when the recorder stops. On a very busy Mac it may never answer.
for _ in $(seq 30); do kill -0 "$REC" 2>/dev/null || break; sleep 1; done
kill -9 "$REC" 2>/dev/null
exit "$RESULT"
