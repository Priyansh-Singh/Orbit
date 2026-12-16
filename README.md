# Orbit: a calm, visual planner for ADHD brains

A native SwiftUI iPhone app (iOS 16.4+) with a dark, soft-serif look: routines split into Anytime / Morning / Afternoon / Evening, one-tap check-off with confetti, double-tap to skip, gentle streaks with collectible orbs, a visual focus timer, and a brain-dump planner that turns messy text or speech into a plan.

On iOS 26 the floating buttons and the tab bar use Liquid Glass, and content scrolls softly under the pinned headers. The streak flame, the completed-tasks orb and the milestone orbs idle-animate. Turning on Reduce Motion in iPhone Settings stills them.

Everything stays on the phone. There are no accounts, no paywall and no network calls.

## What's inside

- **Onboarding:** your name, then morning, afternoon and evening routine pickers with "Suggest for me". A falling-emoji celebration, a reminders prompt, a starter-lists picker, a practice round (tap once to complete, twice to skip) and "slide to start my streak".
- **Day plan:** week strip (swipe for other weeks), collapsible time-of-day sections, an "up next" highlight and a progress bar. Each task has an emoji, colour, start time, duration, repeat days, notes and tiny steps (subtasks checked off per day). Long-press a task to skip it, focus on it, move it to tomorrow or delete it.
- **To-do lists:** High / Medium / Low / To-do sections, fast inline entry (keep typing and pressing return), suggestions for each list, and "Add to today's plan".
- **Focus:** a time-timer dial you drag to set (1–60 min). It keeps running across tabs, notifies you when time is up, and has optional generated brown, pink or white noise that keeps playing in the background.
- **Progress:** gentle streaks (one missed day is forgiven), 8 milestone orbs (Spark → Full Orbit), completed count, a weekly bar chart, and a daily mood and reflection log.
- **Brain dump:** type or tap **Speak**. Plain-language times like "gym at 6pm", "tomorrow", "tonight", "asap", "for 30 min" and "no rush" are understood. Then add the result to your day or to your To-do list.
- **Reminders:** local notifications before timed tasks (lead time is set in Settings).
- **Sync:** keeps every device in step through a folder in iCloud Drive (details below).

## Sync with iCloud Drive

1. On your main device, open Settings › Sync › **Choose a folder**, then pick or create a folder in iCloud Drive (for example iCloud Drive › Orbit).
2. On another device, either pick the same folder in Settings, or on a fresh install tap **Already use Orbit? Restore from iCloud Drive** on the welcome screen.

Each device writes only its own file in that folder (`Orbit-<device id>.json`) and reads the others', so one device can never save over another's changes. Every change carries the time it was made, and deletions are written down rather than guessed from what's missing. When two devices changed the same thing, the newest change wins, and an edit beats a deletion that hadn't seen it. Settings such as haptics and reminders stay separate on each device. The full rules are in [docs/sync-v2.md](docs/sync-v2.md).

Orbit 1 kept a single shared `Orbit.json`. The first time a newer Orbit syncs with that folder it moves the data over and leaves `Orbit.json` as a backup, so update Orbit on every device.

It syncs a couple of seconds after a change, when the app opens, and every 30 seconds while it's open. This needs no paid developer account and no iCloud setup in Apple's developer portal. It also works with any Files location that syncs, such as Google Drive or Dropbox.

## Install it with your developer certificate

The IPA is **unsigned**: iOS needs it signed with your own certificate before it will install.

**Sideloadly (Windows or Mac):** open Sideloadly, drag in `Orbit-unsigned.ipa`, sign in with the Apple ID on your developer account (or open Advanced options and use your `.p12` and `.mobileprovision`), then press Start. On the phone, trust the profile under Settings › General › VPN & Device Management. You'll also need Developer Mode turned on, under Settings › Privacy & Security.

**zsign (command line):**
```
zsign -k dev.p12 -p 'p12-password' -m dev.mobileprovision -b com.yourname.orbit -o Orbit.ipa Orbit-unsigned.ipa
```
Install the result with Apple Configurator, Xcode's Devices window, or `ideviceinstaller -i Orbit.ipa`.

**On-device signers** that take a `.p12` and `.mobileprovision` also work.

If your provisioning profile is for one specific App ID, change the bundle ID to match it (the `-b` flag in zsign, or the bundle ID field in Sideloadly). The default is `com.orbitplanner.app`.

## Build it yourself

**With a Mac:** open `Orbit.xcodeproj` in Xcode 26 or later (the iOS 26 SDK is needed for Liquid Glass). Under Signing & Capabilities pick your Team, plug in your iPhone and press Run.

**Without a Mac (GitHub Actions):** push this folder to a GitHub repo. Then go to the Actions tab, choose **Build unsigned IPA** and click Run workflow. The IPA shows up as a downloadable artifact on the finished run (it uses a free macOS runner).

**On Linux:** `tools/build_ipa.py` cross-compiles with a Swift 6 Linux toolchain, an iPhoneOS SDK folder and `ld64.lld`:
```
python3 tools/build_ipa.py --swiftc /path/to/swiftc --sdk /path/to/iPhoneOS16.5.sdk --ld /usr/bin/ld64.lld
```

`tools/gen_xcodeproj.py` regenerates the Xcode project if you add or rename files.

## Not included (yet)

Home Screen widgets, calendar import.

## Credits

The heading font is built from Fraunces (SIL Open Font License, see `Orbit/Resources/Fonts/OFL-Fraunces.txt`), renamed to "Orbit Serif" as the OFL allows. The app icon and milestone orbs are original drawings.
