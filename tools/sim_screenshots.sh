#!/bin/bash
# Builds Orbit for the iOS Simulator, opens each screen in screenshot mode and saves a PNG of it.
# Usage: tools/sim_screenshots.sh <output-folder>
set -uo pipefail
OUT="${1:-shots}"
mkdir -p "$OUT"

# iPhone 16e has the same 390x844pt screen and safe areas as an iPhone 13, on the newest iOS runtime.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(runtime):
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
phones = []
for runtime in sorted(devices, key=version, reverse=True):
    if "iOS" in runtime:
        phones += [d for d in devices[runtime] if d["name"].startswith("iPhone")]
pick = [d for d in phones if d["name"] == "iPhone 16e"] or [d for d in phones if d["name"] == "iPhone 17e"] or phones
print(pick[0]["udid"])
print(pick[0]["name"], file=sys.stderr)')
echo "Simulator: $UDID"

xcodebuild -project Orbit.xcodeproj -scheme Orbit -configuration Debug -sdk iphonesimulator \
  -destination "id=$UDID" -derivedDataPath build-sim CODE_SIGNING_ALLOWED=NO build -quiet || exit 1

xcrun simctl boot "$UDID" 2>/dev/null
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl ui "$UDID" appearance dark 2>/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 2>/dev/null

APP=build-sim/Build/Products/Debug-iphonesimulator/Orbit.app
BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
xcrun simctl install "$UDID" "$APP" || exit 1
echo "$UDID" > /tmp/orbit_sim_udid
echo "$BID" > /tmp/orbit_sim_bid

SCREENS="onb-welcome onb-morning onb-afternoon onb-celebrate onb-notify onb-lists onb-tutorial onb-streak day day-scroll day-toast detail editor lists focus focus-running progress progress-scroll planner planner-results mood settings"
for s in $SCREENS; do
  xcrun simctl terminate "$UDID" "$BID" >/dev/null 2>&1
  xcrun simctl launch "$UDID" "$BID" -demoScreen "$s" >/dev/null
  sleep 5
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$s.png" >/dev/null 2>&1
  echo "captured $s"
done

# Console output of the trophy-toast demo, to check that the toast is shown.
xcrun simctl terminate "$UDID" "$BID" >/dev/null 2>&1
xcrun simctl launch --console-pty "$UDID" "$BID" -demoScreen day-toast > "$OUT/day-toast-log.txt" 2>&1 &
LOGPID=$!
sleep 7
kill "$LOGPID" 2>/dev/null
grep "TOAST" "$OUT/day-toast-log.txt" || echo "no TOAST lines"

# Short clips to check the idle animations (flame, orb, milestone orb, tab bar glyph).
for s in progress day; do
  xcrun simctl terminate "$UDID" "$BID" >/dev/null 2>&1
  xcrun simctl launch "$UDID" "$BID" -demoScreen "$s" >/dev/null
  sleep 4
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/$s.mp4" >/dev/null 2>&1 &
  REC=$!
  sleep 6
  kill -INT "$REC" 2>/dev/null
  wait "$REC" 2>/dev/null
  echo "recorded $s.mp4"
done

# Any crash reports from the simulator end up on the host.
find ~/Library/Logs/DiagnosticReports -name "Orbit*" -mmin -30 -exec cp {} "$OUT/" \; 2>/dev/null
ls "$OUT"
