# Orbit sync, version 2

This is the contract every Orbit app follows when it shares data, either through a sync folder (iCloud Drive, Dropbox, Google Drive or any folder that a sync client keeps in step) or through a private GitHub repository. The iPhone app, the Windows app and the MCP server for Claude all read and write the same files in the same way. Wherever this page says "the folder", the top of the repository works the same.

## Why version 2

Version 1 kept one shared `Orbit.json` that every device rewrote. A device that saved before the newest copy had reached it wrote back an old view, and anything missing from that view looked like a deletion to the next device. Tasks, ticks and list items could disappear.

Version 2 fixes that with three rules:

1. **One file per device.** A device writes only its own file and reads everyone else's. No file ever has two writers, so no save can overwrite another device's work.
2. **Deletions are written down.** Deleting or unticking something writes a deletion marker. A record that is missing from a file only means that device never changed it.
3. **Every record carries the time it last changed.** When devices disagree, the newest change wins, and an edit beats a deletion that didn't know about it.

## Files in the sync folder

| File | Written by | What it holds |
| --- | --- | --- |
| `Orbit-<device id>.json` | that one device | the changes this device has made (see below) |
| `Orbit-proposals.json` | the MCP server only | tasks Claude has suggested and nobody has approved yet |
| `Orbit.json` | Orbit 1.x only | the old shared file. Version 2 reads it once to move data over, then leaves it alone as a backup |

A device id is a random UUID, made once per install and kept in that install's settings. It is lower case in file names.

Apps ignore any other file in the folder, and any file whose `format` is newer than they understand (they show "Update Orbit on this device" instead of syncing).

## A device file

```json
{
  "format": 2,
  "device": { "id": "3f0c…", "name": "Priyansh's iPhone", "app": "Orbit for iPhone" },
  "savedAt": "2026-12-16T09:02:11.481Z",
  "records": {
    "task/6B1E…": { "at": "2026-12-16T09:01:58.120Z", "value": { "id": "6B1E…", "title": "Gym", "minutes": 60, "…": "…" } },
    "status/2026-12-16|6B1E…": { "at": "2026-12-16T09:02:03.004Z", "value": "done" },
    "item/default/9D2A…": { "at": "2026-12-15T18:40:00.000Z", "deleted": true, "seen": "2026-12-15T17:12:09.500Z" }
  }
}
```

- `records` holds only what **this device** changed: the latest change it made to each record. It never copies other devices' records.
- Each record has `at`, the moment of the change, and either a `value` or `"deleted": true`.
- A deletion also has `seen`: the `at` of the version the device was looking at when it deleted it (left out if it never had one). That is how an edit made elsewhere, which the deleting device never saw, survives (see Merging).
- All times are ISO 8601 in UTC with milliseconds, like `2026-12-16T09:02:11.481Z`. Readers also accept times without milliseconds.
- Dates inside values (`createdAt`, `doneAt`, a mood's `updatedAt`) use the same format.
- Writers save atomically: write a temporary file next to it, then rename it over the old one.

## Record keys

| Key | Value | Notes |
| --- | --- | --- |
| `profile/name` | string | the person's name |
| `profile/onboarded` | `true` | |
| `task/<task id>` | a task, as in `PlanTask` | the whole task, sub-steps included. See the optional fields below |
| `status/<day>\|<task id>` | `"done"` or `"skipped"` | unticking deletes the record |
| `subtask/<day>\|<task id>\|<sub-step id>` | `true` | a sub-step ticked on that day. Unticking deletes it |
| `list/<list id>` | `{ "id", "name", "emoji", "templateId", "isDefault", "order" }` | the list without its items. The built-in To-do list always uses the key `list/default`, whatever its id, so two fresh installs share one To-do list |
| `item/<list key>/<item id>` | a to-do item, as in `TodoItem`, plus `"order"` | `<list key>` is the list id, or `default`. `minutes`, `notes`, `subtasks` and `tags` are optional: leave them out when they're empty |
| `mood/<day>` | a mood entry, as in `MoodEntry` | |
| `active/<day>` | `true` | a day on which the person did something (for streaks) |
| `milestone/<days>` | `true` | an unlocked streak milestone |
| `count/completed/<device id>` | number | this device's share of the "tasks completed" total |
| `count/focus/<day>/<device id>` | number | this device's share of focus minutes on that day |
| `count/best/<device id>` | number | the best streak this device has seen |
| `price/…`, `earn/…`, `goal/…` and 20 more | see [game.md](game.md) | points, goals and planets. Apps from before the game leave these alone |

`<day>` is a local calendar date, `YYYY-MM-DD`. Ids are UUIDs as the apps make them, upper case.

`order` is a number: lists and items are shown sorted by it, then by `createdAt`.

### Fields added later

These were added without a new format version. An app leaves them out until they're used, and an app that doesn't know them ignores them. When such an older app edits that task, its copy can be saved without them.

| Where | Field | Meaning |
| --- | --- | --- |
| task, to-do item | `tags` | a list of strings, without `#`. Two tags that differ only in capitals are the same tag |
| task | `order` | where an untimed task sits in its part of the day, on the same scale as minutes after midnight. Without it, the task comes after everything timed, oldest first |
| task | `autoStart` | `true` if its focus timer starts by itself at its start time |
| sub-step | `minutes` | how long the step gets on the focus timer, 1 to 60 |
| task | `color` | 0 to 9 is one of the pastels. From `0x1000000` (16777216) it's any colour: that number plus its `0xRRGGBB` value |

Calendar events, calendar addresses, imported-reminder ids, theme, font, sound and app icon stay on each device.

### Counters

Counting things like "tasks completed" can't use "newest wins", or two devices that each completed a task would end up showing one. So every device keeps its **own share** under a key that ends in its device id, and only it writes that key.

- Tasks completed = the sum of every `count/completed/…` share.
- Focus minutes on a day = the sum of every `count/focus/<day>/…` share.
- Best streak = the largest `count/best/…` value.

A share can be negative: unticking on this iPhone a task that was ticked on the PC takes one off this iPhone's share.

When data moves over from `Orbit.json`, its totals go in as shares owned by the id `legacy` (`count/completed/legacy` and so on), so a second device moving the same file over doesn't count them twice.

## Merging

To build the current state, an app reads every device file (its own included) and, for each key, picks one record:

1. The record with the newest `at` wins.
2. If that winner is a deletion, look for records that are not deletions and whose `at` is newer than the deletion's `seen` (or any, if it has no `seen`). If there are any, the newest of those wins instead: it's an edit the deleting device never saw.
3. If two records have exactly the same `at`, a value beats a deletion, then the larger device id wins.

Counter keys merge by the sums and maximum above instead.

Every app must produce the same result from the same files. The shared test cases in `Tests/LogicTests` are the check.

## Saving changes

Each app keeps two things of its own, outside the sync folder:

- its **own records**, which is exactly what it last wrote to its device file, and
- the **last merged state**: what its local data matched after its last sync.

To sync, an app:

1. Compares its local data with the last merged state. Every record that is new or different becomes an own record with `at` = now. Every record that is gone becomes a deletion with `at` = now and `seen` = the `at` of the record it replaced.
2. Works out its counter shares: its share goes up or down by however much its local totals moved since the last merged state.
3. Reads the other device files, merges everything, and updates its local data to match.
4. Writes its device file, but only if its own records changed.
5. Saves the new last merged state.

Because a device only ever adds its own records, a device that saves from an out-of-date view loses nothing: the other devices' changes stay in their own files, and the next merge picks them up.

Clocks: devices set their clocks automatically, so they agree to within a second or two. If one device's clock is far off, its changes win or lose ties more often than they should, but nothing is lost.

## Storage

The same files can live in either place. An app treats both as a flat list of named files.

### A folder

Any folder the system can open. On iPhone the user picks it in Files and Orbit keeps a security-scoped bookmark. Reads and writes go through `NSFileCoordinator`, and iCloud placeholders (`.Orbit-….json.icloud`) count as their real names.

### A GitHub repository

The files sit at the top of a repository the user owns, ideally private, next to anything else there (a README is fine). The user makes a fine-grained personal access token limited to that one repository, with **Contents: Read and write**, and pastes it with the repository name (`owner/name`). The iPhone app keeps the token in the Keychain. This works however the app was signed, because it is ordinary HTTPS.

All calls go to `https://api.github.com` with `Authorization: Bearer <token>`, `Accept: application/vnd.github+json` and `X-GitHub-Api-Version: 2022-11-28`.

| Step | Call | Notes |
| --- | --- | --- |
| Check the repository | `GET /repos/{owner}/{repo}` | 401: the token is wrong or expired. 404: no such repository, or the token can't see it. |
| List files | `GET /repos/{owner}/{repo}/contents` | Send the last `ETag` as `If-None-Match`; 304 means nothing changed and doesn't count against the rate limit. A brand-new repository answers 404 "This repository is empty.", which means no files. |
| Read a file | `GET /repos/{owner}/{repo}/git/blobs/{sha}` | Base64 `content`. A SHA always means the same bytes, so apps cache by SHA and only download files whose SHA changed. Don't use `download_url`: it can lag behind. |
| Save this device's file | `PUT /repos/{owner}/{repo}/contents/{name}` | Body: `message`, `content` (base64) and, when the file exists, its current `sha`. 409 or 422 means the SHA was stale: list again and retry once. 403 means the token can't write. |

Each save is one commit, with a message like `Orbit: saved from Priyansh's iPhone`. To keep the history readable and stay well under GitHub's limits, apps wait for a 5-second pause in editing and keep their own saves at least 20 seconds apart. They poll the listing every 30 seconds while open. On a rate-limit answer (403 or 429 with `retry-after` or `x-ratelimit-remaining: 0`), they stop until the time GitHub gives.

Only the default branch is used. A device still never writes another device's file, so commits from different devices never touch the same file.

## Connecting a device to a folder

When the folder or repository already has Orbit data, the app asks what to do:

- **Use the folder's copy** (shown as "Use GitHub's copy" for a repository): local data is replaced by the merged state of the folder. The device starts with no own records.
- **Merge both**: every local record becomes an own record, so both sets are kept. Routines that both devices made during onboarding (same title, time of day and days) are kept once.
- **Keep only this device's data**: every local record becomes an own record, every other record in the folder gets a deletion, and the counter shares are set so the totals match this device.

## Moving over from version 1

The first time a version 2 app syncs with a folder that has `Orbit.json` and no device file of its own:

1. It merges `Orbit.json` into its local data the version 1 way, as version 1 would have.
2. It writes its device file with every local record.
3. It writes the old totals as `legacy` counter shares.
4. It never writes `Orbit.json` again.

Update Orbit on every device: a device still on version 1 keeps writing only `Orbit.json`, and version 2 devices won't see its changes after they have moved over.

## Claude's suggestions (`Orbit-proposals.json`)

Only the MCP server writes this file. The apps read it, show the suggestions, and record what happened to each one in their own device file.

```json
{
  "format": 2,
  "savedAt": "2026-12-16T09:00:00.000Z",
  "proposals": [
    {
      "id": "p-7c1d…",
      "createdAt": "2026-12-16T08:58:00.000Z",
      "source": "Brain dump",
      "tasks": [
        { "id": "A1B2…", "title": "Reply to Aditi about Friday", "emoji": "✉️", "minutes": 10, "day": "2026-12-16", "startMinute": 870, "subtasks": [] }
      ],
      "flags": [ { "taskId": "…", "reason": "2 h with 6 steps. Smaller pieces are easier to start." } ]
    }
  ]
}
```

- When the person approves, the app adds the chosen tasks as its own `task/…` records, using the task ids from the proposal, so two devices approving the same suggestion still make one task.
- The app also writes `proposal/<proposal id>/<task id>` with `"added"` or `"dismissed"`, so every device and the MCP server can see the suggestion was handled.
- The MCP server never writes `task/…` records and never writes a device file.
