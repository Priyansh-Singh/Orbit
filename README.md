# Orbit: a calm, visual planner for ADHD brains

A native SwiftUI iPhone app (iOS 16.4+) with a dark, soft-serif look: routines split into Anytime / Morning / Afternoon / Evening, one-tap check-off with confetti, double-tap to skip, gentle streaks with animated milestones, a visual focus timer, and a brain-dump planner that turns messy text or speech into a plan.

On iOS 26 the floating buttons and the tab bar use Liquid Glass, and content scrolls softly under the pinned headers. The streak flame, the completed-tasks orb and the milestone icons idle-animate. Turning on Reduce Motion in iPhone Settings stills them.

Everything stays on the phone unless you turn on sync or Gemini. There are no accounts and no paywall.

## What's inside

- **Onboarding:** your name, then morning, afternoon and evening routine pickers with "Suggest for me". A falling-emoji celebration, a reminders prompt, a starter-lists picker, a practice round (tap once to complete, twice to skip) and "slide to start my streak".
- **Day, week and month:** switch at the top. The week lists its seven days under each other, the month shows a dot for each thing and the chosen day below. Hold a task to drag it to another place, another part of the day or another day.
- **Day plan:** week strip (swipe for other weeks), collapsible time-of-day sections, an "up next" highlight and a progress bar. Each task has an emoji, colour, start time, duration, repeat days, notes and tiny steps (subtasks checked off per day). Tap **+** or a dashed slot to type or say a new one, and **•••** there for the full page. Tap a task to start it, skip it, reschedule it or move it to a list. Long-press a task to skip it, focus on it, move it to tomorrow or delete it.
- **Routines:** tasks that repeat on two or more days a week fold into one card each for the morning, afternoon and night, so the rest of the day is easy to find. Tap a card to open it. Turn this off under Settings › Feel › **Group routines**.
- **Leftovers:** things you didn't get to come back as one card. Move each to today or tomorrow, mark it done, or let it go. Repeating tasks never pile up there.
- **Tags:** add them to any task or to-do, then show only one from the ••• menu.
- **Calendars and Reminders:** Settings › Calendars and reminders shows the calendars on your iPhone (iCloud, Google, Outlook…) in your plan, and copies over what's in Apple Reminders. Tap an event to turn it into a task or hide it.
- **To-do lists:** High / Medium / Low / To-do sections, fast entry (keep typing and pressing return), suggestions for each list, and "Add to today's plan". Tap an item to give it a length, steps and notes.
- **Points and planets:** every task is worth 1 to 10 points for what it takes out of you, and a day's bar says when it was a good day. A long goal is a planet that grows as the goal gets done, its big steps are moons, and good days send probes that bring something back for good. With [Claude](#claude-the-game-master) as the game master, prices, the bar and how far you are fit you. The rules are in [docs/game.md](docs/game.md).
- **Focus:** a time-timer dial you drag to set (1–60 min). While it runs, the ring fills up around the task's emoji, and you can add a minute, pause, or turn the end alert off. It keeps running across tabs, notifies you when time is up, and has optional generated brown, pink or white noise that keeps playing in the background.
  Steps can have their own minutes, and then the timer goes through them one by one. A task can also start its timer by itself at its time.
- **Widgets:** Up next, Today (tick things off on the Home Screen) and Streak, for the Home Screen and the Lock Screen. A running focus timer shows on the Lock Screen with buttons to pause, add a minute or end it.
- **Siri and Shortcuts:** "Add a task in Orbit", "What's next in Orbit?", "I'm done in Orbit", "Start a focus timer in Orbit" and "Brain dump in Orbit".
- **Look and sound:** dark or light, Lexend or OpenDyslexic letters, a sound when you finish something, nine app icons, any colour and any emoji.
- **Progress:** gentle streaks (one missed day is forgiven), 8 animated milestones (Spark → Full Orbit) that tint the screen as you reach them, completed count, a weekly bar chart, and a daily mood and reflection log. On iOS 26 it's the other side of the Planet tab: the switch on top turns it over.
- **Brain dump:** type, tap **Speak**, or take a photo of a list, a letter or a whiteboard. Without Gemini the photo is read on your iPhone. Plain-language times like "gym at 6pm", "tomorrow", "tonight", "asap", "for 30 min" and "no rush" are understood. Then add the result to your day or to your To-do list.
- **Gemini (optional):** with your own free Google key, Google's Gemini plans the brain dump instead, with times, lengths, tags and timed steps, and **Break it down for me** on a task suggests tiny steps (details below).
- **Reminders:** local notifications before timed tasks (lead time is set in Settings).
- **Sync:** keeps every device in step through a private GitHub repository or a folder in iCloud Drive (details below).

## Gemini

Set it up in Settings › Planning help, or from the brain dump page: make a key at [Google AI Studio](https://aistudio.google.com/apikey) (free, no card) and paste it in Orbit. The key is kept in the iPhone's Keychain and isn't synced, so paste it on each device.

- Orbit sends only what you ask about: the brain dump or photo to plan, with the names of your tags; the name, length and steps of a task you break down; the name of a goal it drafts; and what you wrote about a task you did part of. If you let it guess points for new tasks, it also gets their names and lengths, and Claude's short guide to your prices. It never sends the rest of your planner.
- On Google's free tier, what you send can be used to improve its products, and people there may read it. Leave out anything private.
- Orbit asks `gemini-3.8-flash` first, then `gemini-3.6-flash` and `gemini-3.5-flash-lite` if that one is busy or its free requests are used up. If none can answer, or you're offline, the built-in rules make the plan and Orbit says so.

The instructions and limits are in `Orbit/Model/Gemini.swift`, and in `src/model/gemini.ts` in the Windows app. Keep the two in step.

## Claude, the game master

The points work without any AI: over 200 kinds of task have a price in the app, and the bar follows what you really manage. Claude makes them fit you. It doesn't run inside Orbit. It works on the sync repository, with a skill in your own Claude account that reads the day, writes prices, tomorrow's bar and how far your goals are, and leaves a short check-in with up to three ideas that you accept with a tap.

- **Ask Claude** in Orbit opens Claude with the question already typed. The points show up in Orbit after the next sync.
- A scheduled task in Claude can do the check-in every night, with the phone and the PC off.

## Sync

Orbit can keep its sync files in either of two places. Use the same one on every device.

### A private GitHub repository

This works however Orbit was installed, including with a certificate that can't open iCloud Drive folders, because Orbit only makes ordinary web requests.

1. On GitHub, make a new **private** repository, for example `orbit-data`, and tick **Add a README**.
2. Make a [fine-grained personal access token](https://github.com/settings/personal-access-tokens/new). Under repository access choose **Only select repositories** and pick that repository. Under permissions add **Contents** and set it to **Read and write**.
3. In Orbit open Settings › Sync › **Sync with GitHub**, enter the repository as `you/orbit-data` and paste the token.
4. On another device do the same, or on a fresh install tap **Already use Orbit? Restore your data › From GitHub** on the welcome screen.

Every save is a commit, so the repository's history shows what changed and when. When the token expires, Orbit says so in Settings and you paste a new one.

### A folder in iCloud Drive

1. On your main device, open Settings › Sync › **Use a folder in Files**, then pick or create a folder in iCloud Drive (for example iCloud Drive › Orbit).
2. On another device, either pick the same folder in Settings, or on a fresh install tap **Already use Orbit? Restore your data › From a folder in Files** on the welcome screen.

If the folder picker closes without doing anything, the app's signing profile probably doesn't match its bundle ID. Use GitHub sync instead.

### How it merges

Each device writes only its own file (`Orbit-<device id>.json`) and reads the others', so one device can never save over another's changes. Every change carries the time it was made, and deletions are written down rather than guessed from what's missing. When two devices changed the same thing, the newest change wins, and an edit beats a deletion that hadn't seen it. Settings such as haptics and reminders stay separate on each device. The full rules are in [docs/sync-v2.md](docs/sync-v2.md).

Orbit 1 kept a single shared `Orbit.json` in a folder. The first time a newer Orbit syncs with that folder it moves the data over and leaves `Orbit.json` as a backup, so update Orbit on every device.

It syncs a few seconds after a change, when the app opens, when you leave it, and every 30 seconds while it's open. While Orbit is closed, Background App Refresh lets iOS wake it now and then to bring in changes and set their reminders; iOS decides when. Neither option needs a paid developer account or any iCloud setup in Apple's developer portal. The folder option also works with any Files location that syncs, such as Google Drive or Dropbox.

## Install it with your developer certificate

The IPA is **unsigned**: iOS needs it signed with your own certificate before it will install.

There are two files:

- `Orbit-unsigned.ipa` has everything. Its widgets are a small second app inside Orbit (`com.orbitplanner.app.widgets`), and that needs signing too. A wildcard profile covers both. With a profile for one App ID, sign the widgets with a second one, or use the other file.
- `Orbit-unsigned-no-widgets.ipa` is the same Orbit without the widgets and the Lock Screen timer. Use it if signing or installing the first one fails.

To fill the widgets, Orbit needs a place it shares with them: an app group in both signing profiles (any name works, Orbit finds it), or a profile that lets both use the same keychain. Without either, the widgets say so.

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

**Without a Mac (GitHub Actions):** push this folder to a GitHub repo. Then go to the Actions tab, choose **Build unsigned IPA** and click Run workflow. The IPA shows up as a downloadable artifact on the finished run (it uses GitHub's macOS minutes).

**Without a Mac (Codemagic):** `codemagic.yaml` does the same on [Codemagic](https://codemagic.io), which has its own free Mac minutes. Add this repository there, press **Start new build**, then pick the branch and **Orbit quick build**. Both IPA files are listed on the finished build. **Orbit full test** also takes the simulator screenshots and runs the sync self-test. Neither starts by itself, unless you push to the branch `codemagic/quick` or `codemagic/full`.

**On Linux:** `tools/build_ipa.py` cross-compiles the app (without its widgets) with a Swift 6 Linux toolchain, an iPhoneOS SDK folder and `ld64.lld`:
```
python3 tools/build_ipa.py --swiftc /path/to/swiftc --sdk /path/to/iPhoneOS16.5.sdk --ld /usr/bin/ld64.lld
```

`tools/gen_xcodeproj.py` regenerates the Xcode project if you add or rename files.

## Credits

The heading font is built from Fraunces (SIL Open Font License, see `Orbit/Resources/Fonts/OFL-Fraunces.txt`), renamed to "Orbit Serif" as the OFL allows. The app icon and milestone icons are original drawings.
