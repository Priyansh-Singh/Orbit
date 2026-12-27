#!/bin/bash
# Touches the tab bar, the top buttons and a planet in the simulator that sim_screenshots.sh started, and films most of it.
# Usage: tools/sim_touchtest.sh <output-folder>
set -uo pipefail
mkdir -p "${1:-shots}/logs"
OUT=$(cd "${1:-shots}" && pwd)
UDID=$(cat /tmp/orbit_sim_udid)
python3 tools/gen_xcodeproj.py --touch-tests || exit 1

xcodebuild build-for-testing -project Orbit.xcodeproj -scheme Orbit -configuration Debug -sdk iphonesimulator \
  -destination "id=$UDID" -derivedDataPath build-sim CODE_SIGNING_ALLOWED=NO -quiet || exit 1

# run <name> <which tests>
run() {
  TEST_RUNNER_PICTURES="$OUT" xcodebuild test-without-building -project Orbit.xcodeproj -scheme Orbit -configuration Debug \
    -sdk iphonesimulator -destination "id=$UDID" -derivedDataPath build-sim "$2" 2>&1 | tee "$OUT/logs/$1.txt" | grep -E "error:|Test Case|BAR|Executed"
  return "${PIPESTATUS[0]}"
}

FAILED=0
xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/touch.mp4" >/dev/null 2>&1 &
REC=$!
sleep 1
run touch -skip-testing:OrbitTouchTests/TouchTests/testProbe || FAILED=1
kill -INT "$REC" 2>/dev/null
# The film is written when the recorder stops. On a very busy Mac it may never answer.
for _ in $(seq 30); do kill -0 "$REC" 2>/dev/null || break; sleep 1; done
kill -9 "$REC" 2>/dev/null
# A living planet makes a film too big for GitHub, and filming it slows the simulator down. This one keeps pictures.
run probe -only-testing:OrbitTouchTests/TouchTests/testProbe || FAILED=1
exit $FAILED
