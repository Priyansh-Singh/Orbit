#!/bin/bash
# Touches the tab bar, the top buttons and a planet in the simulator that sim_screenshots.sh started, and films it.
# Usage: tools/sim_touchtest.sh <output-folder>
set -uo pipefail
mkdir -p "${1:-shots}/logs"
OUT=$(cd "${1:-shots}" && pwd)
UDID=$(cat /tmp/orbit_sim_udid)
python3 tools/gen_xcodeproj.py --touch-tests || exit 1

xcodebuild build-for-testing -project Orbit.xcodeproj -scheme Orbit -configuration Debug -sdk iphonesimulator \
  -destination "id=$UDID" -derivedDataPath build-sim CODE_SIGNING_ALLOWED=NO -quiet || exit 1

# film <name> <which tests>
film() {
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/$1.mp4" >/dev/null 2>&1 &
  local rec=$! result
  sleep 1
  TEST_RUNNER_PICTURES="$OUT" xcodebuild test-without-building -project Orbit.xcodeproj -scheme Orbit -configuration Debug \
    -sdk iphonesimulator -destination "id=$UDID" -derivedDataPath build-sim "$2" 2>&1 | tee "$OUT/logs/$1.txt" | grep -E "error:|Test Case|BAR|Executed"
  result=${PIPESTATUS[0]}
  kill -INT "$rec" 2>/dev/null
  # The film is written when the recorder stops. On a very busy Mac it may never answer.
  for _ in $(seq 30); do kill -0 "$rec" 2>/dev/null || break; sleep 1; done
  kill -9 "$rec" 2>/dev/null
  # GitHub takes no files over 100 MB. Making it smaller while the test runs would slow the simulator down.
  if [ -n "$(find "$OUT/$1.mp4" -size +80M 2>/dev/null)" ]; then
    avconvert --source "$OUT/$1.mp4" --output "$OUT/$1-small.mp4" --preset Preset1920x1080 --replace >/dev/null 2>&1
    mv -f "$OUT/$1-small.mp4" "$OUT/$1.mp4" 2>/dev/null || rm -f "$OUT/$1.mp4"
  fi
  return "$result"
}

FAILED=0
film touch -skip-testing:OrbitTouchTests/TouchTests/testProbe || FAILED=1
# A living planet makes a big film, so it gets its own.
film probe -only-testing:OrbitTouchTests/TouchTests/testProbe || FAILED=1
exit $FAILED
