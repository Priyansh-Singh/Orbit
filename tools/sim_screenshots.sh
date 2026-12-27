#!/bin/bash
# Builds Orbit for the iOS Simulator, opens each screen in screenshot mode and saves a PNG of it.
# Usage: tools/sim_screenshots.sh <output-folder>
set -uo pipefail
OUT="${1:-shots}"
mkdir -p "$OUT"

# GitHub's Macs are sometimes so busy that a simulator command never answers. This one gives up instead of waiting for ever.
sim() { perl -e 'alarm shift; exec @ARGV' "${LIMIT:-60}" xcrun simctl "$@"; }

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

# Show the on-screen keyboard, as a phone would.
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
xcrun simctl boot "$UDID" 2>/dev/null
xcrun simctl bootstatus "$UDID" -b >/dev/null
# Skip the keyboard's own "slide to type" introduction.
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl ui "$UDID" appearance dark 2>/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 2>/dev/null

APP=build-sim/Build/Products/Debug-iphonesimulator/Orbit.app
BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
LIMIT=180 sim install "$UDID" "$APP" || exit 1
echo "$UDID" > /tmp/orbit_sim_udid
echo "$BID" > /tmp/orbit_sim_bid

mkdir -p "$OUT/logs"
SCREENS="${SCREENS:-planet light:planet planet-scroll light:planet-scroll planet-more light:planet-more light:planet-first planet-reveal light:planet-reveal light:planet-probe light:planet-found light:planet-goal planet-edit light:planet-step light:planet-rest light:planet-level news-level light:news-level light:news-moon day-game light:day-game light:detail-game detail-game light:part-game light:quick-game light:lists day-left leftovers day-tags detail-tags editor-tags focus-steps onb-welcome onb-morning onb-afternoon onb-celebrate onb-notify onb-lists onb-tutorial onb-streak day day-scroll day-routine day-flat day-toast tab-switch detail detail-routine reschedule editor editor-new quick-add lists lists-add lists-item focus focus-running focus-paused focus-plain progress progress-scroll progress-0 progress-1 progress-3 progress-4 progress-5 progress-6 progress-7 progress-8 planner planner-results planner-gemini planner-gemini-thinking planner-gemini-results planner-gemini-busy planner-photo planner-photo-gemini week month cal-day cal-week cal-month cal-settings cal-reminders widgets detail-gemini editor-gemini mood settings settings-off settings-gemini settings-gemini-setup github-sync light:day light:day-left light:detail light:editor light:quick-add light:focus light:focus-running day-done light:day-done lists-done light:lists-done light:progress light:progress-0 light:progress-6 light:progress-8 light:progress-scroll light:focus-paused light:settings light:day-routine light:mood light:planner light:planner-results light:cal-day light:cal-week light:cal-month light:widgets lexend:day dyslexic:day dyslexic:detail}"
# The first start in a new simulator takes longer than the pictures wait for.
sim launch "$UDID" "$BID" -demoScreen day >/dev/null 2>&1
sleep 20
# So does the first text field: the simulator reads the keyboard's files from a slow disk.
sim terminate "$UDID" "$BID" >/dev/null 2>&1
sim launch "$UDID" "$BID" -demoScreen settings >/dev/null 2>&1
sleep 20

for s in $SCREENS; do
  sim terminate "$UDID" "$BID" >/dev/null 2>&1
  # "light:day" is the day in light mode, "lexend:day" the day in that font.
  look=${s%%:*}; screen=${s##*:}; extra=()
  if [ "$look" = light ]; then extra=(-demoTheme light); elif [ "$look" != "$screen" ]; then extra=(-demoFont "$look"); fi
  s=${s/:/-}
  # A busy Mac sometimes doesn't start the app at all. Then it's worth another try.
  for try in 1 2 3; do
    xcrun simctl launch --console-pty "$UDID" "$BID" -demoScreen "$screen" ${extra[@]+"${extra[@]}"} > "$OUT/logs/$s.txt" 2>&1 &
    LP=$!
    # The planet is drawn in 3D, which takes a moment longer here.
    case "$screen" in planet*|news*) sleep 11 ;; *) sleep 5 ;; esac
    [ -s "$OUT/logs/$s.txt" ] && break
    echo "$s didn't start (try $try)"
    kill "$LP" 2>/dev/null
    sim terminate "$UDID" "$BID" >/dev/null 2>&1
  done
  sim io "$UDID" screenshot --type=png "$OUT/$s.png" >/dev/null 2>&1
  kill "$LP" 2>/dev/null
  echo "captured $s ($(grep -a -c 'cycle detected' "$OUT/logs/$s.txt") layout cycles)"
done

# Checks: no SwiftUI layout cycles anywhere, the main view redraws when its state changes
# (programmatic tab switch), and the trophy toast really appears.
FAILED=0
CYCLES=$(cat "$OUT"/logs/*.txt | grep -a -c "cycle detected")
echo "layout cycles across all screens: $CYCLES"
[ "$CYCLES" -eq 0 ] || FAILED=1
if [ ! -f "$OUT/logs/tab-switch.txt" ]; then echo "quick look: not every check ran"; exit "$FAILED"; fi
if grep -a -q "TAB main body, tab: focus" "$OUT/logs/tab-switch.txt"; then echo "tab switch: ok"; else echo "tab switch: FAILED"; FAILED=1; fi
if grep -a -q "TOAST visible" "$OUT/logs/day-toast.txt"; then echo "trophy toast: ok"; else echo "trophy toast: FAILED"; FAILED=1; fi

# Any crash reports from the simulator end up on the host.
find ~/Library/Logs/DiagnosticReports -name "Orbit*" -mmin -30 -exec cp {} "$OUT/" \; 2>/dev/null
ls "$OUT"
exit $FAILED
