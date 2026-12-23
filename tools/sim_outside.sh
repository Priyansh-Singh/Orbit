#!/bin/bash
# Pictures of Orbit outside the app: the focus timer in the Dynamic Island and on the Lock Screen, and what iOS
# says about the widgets. Uses the build that sim_screenshots.sh made. Usage: tools/sim_outside.sh <output-folder>
set -uo pipefail
OUT="${1:-shots}"
mkdir -p "$OUT/logs"
APP=build-sim/Build/Products/Debug-iphonesimulator/Orbit.app
BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")

# A phone with a Dynamic Island, on the newest iOS.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(runtime):
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
for runtime in sorted(devices, key=version, reverse=True):
    for d in devices[runtime]:
        if "iOS" in runtime and re.fullmatch(r"iPhone 1[67] Pro", d["name"]):
            print(d["udid"]); print(runtime, d["name"], file=sys.stderr); sys.exit()')
[ -n "$UDID" ] || { echo "no phone with a Dynamic Island here"; exit 1; }

codesign --force --sign - "$APP/PlugIns/OrbitWidgets.appex" && codesign --force --sign - "$APP" || exit 1
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$APP" || exit 1
open -a Simulator --args -CurrentDeviceUDID "$UDID"
sleep 15

# A timer that was running when Orbit was last closed: it goes on, and shows outside the app.
SAVED=$(python3 -c '
import json, time
now = time.time() - 978307200  # Swift counts from 2001
print(json.dumps({"phase": "running", "minutes": 25, "start": now - 420, "end": now + 1080, "pausedRemaining": 0, "sessionTotal": 1500,
                  "label": "Write the report", "emoji": "📝", "color": 4, "steps": []}).encode().hex())')
xcrun simctl launch "$UDID" "$BID" -focus.session "<$SAVED>"
sleep 8
xcrun simctl io "$UDID" screenshot --type=png "$OUT/outside-app.png" >/dev/null 2>&1
xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null
sleep 5
xcrun simctl io "$UDID" screenshot --type=png "$OUT/outside-island.png" >/dev/null 2>&1
osascript -e 'tell application "Simulator" to activate' -e 'delay 1' -e 'tell application "System Events" to keystroke "l" using command down' 2>&1
sleep 4
xcrun simctl io "$UDID" screenshot --type=png "$OUT/outside-lock.png" >/dev/null 2>&1
osascript -e 'tell application "System Events" to keystroke "h" using {command down, shift down}' 2>&1
sleep 4
xcrun simctl io "$UDID" screenshot --type=png "$OUT/outside-lock-awake.png" >/dev/null 2>&1

xcrun simctl spawn "$UDID" log show --last 5m --style compact --predicate 'process == "OrbitWidgets" OR ((process == "chronod" OR process == "liveactivitiesd") AND eventMessage CONTAINS[c] "orbit")' \
  | tail -120 > "$OUT/logs/outside.txt"
grep -c "" "$OUT/logs/outside.txt"
find ~/Library/Logs/DiagnosticReports -name "Orbit*" -mmin -15 -exec cp {} "$OUT/" \; 2>/dev/null
xcrun simctl shutdown "$UDID"
exit 0
