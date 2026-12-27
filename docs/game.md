# The game: points, goals and planets

How Orbit turns finished tasks into points, good days into probes, and long goals into planets. This page is the same in the Windows app's and the iPhone app's repository. The rules themselves are code, in `src/game/` of the Windows app, and everything that needs them runs that one copy.

## Who does what

- **The app** adds up, pays at once and keeps the house rules. It works offline and never waits for an AI.
- **Claude** is the game master. It prices tasks, sets tomorrow's bar, judges how far a goal is and writes the check-in. It works through the sync repository, with the orbit-planner skill: when asked, or every night as a scheduled task.
- **Gemini**, if it's on, guesses a price for a new task (only after someone allows that), drafts the big steps of a goal and estimates how much of a task got done.

The house rules, which hold whatever an AI writes:

- A price that's set moves one point at a time. A price someone set themselves stays.
- Nothing that was earned is ever taken away. A price that turns out higher pays the difference, a lower one only counts from the next time.
- The bar stays between a third of a fair one and a third above it. Two days of pushing in a row are followed by a normal one.
- Only the person ticks things off, moves them, or ends a goal. Ideas from the check-in are offered with a button.

## Points

- A task is worth 1 to 10 points: what it asks of the body and the focus, and how much people dread it. `priceList.ts` has over 200 kinds of task. `match.ts` finds the kind that fits a title and scales it to the length: twice as long is about one and a half times the points.
- A title nobody knows gets a guess and a `~`, until Gemini or Claude gives it a price.
- The first thing of the day pays 2 more. The same thing again that day pays half.
- "Harder than that" pays one more right away, and moves the price up one. "Easier" moves the price down one.
- "I did part of it" pays that share of the points.
- A one-off of five hours or longer that fills a whole day is a big day: a good day and a half, whatever the bar was. The day after starts with a low bar.
- Something put off three times or more is worth a point more.

## Good days, levels and probes

- The bar follows what the last weeks were really like, and aims for about seven good days out of ten. "Too much today" lowers it by a third, "Give me more" adds a challenge worth up to 5 extra points.
- Points divided by the bar is how much of a good day it was: half the bar is half a good day, and one day counts for one and a half at most.
- Levels take ½, 1, 2 and 3 good days, then 5 each. Every level sends a probe. So does every finished moon, and a finished planet sends three.
- A probe lands on one of three glowing spots. What's there is luck: something new, or a bigger version of what's already on the planet.

## Goals

| Goal | In the sky | At once |
| --- | --- | --- |
| months | a planet | 2 |
| a few weeks | a moon, on its own or as a big step of a planet | 3, and up to 8 big steps for each planet |
| this week | a comet, worth half a good day extra when it's done | 3 a week |

A goal is finished (`finish`), counted (`count`, like 12 books) or kept up (`habit`, good weeks with so many days). A planet with big steps is as far as they are, each with its share.

A planet's world comes from a random word that's drawn when the goal is named, so every device draws the same one. It grows through eight stages: dust, after 2 days of work, after 5, at 10 % or 10 days (when it shows what it is), 25 %, 45 %, 70 %, and finished. It never shrinks. After a week without any work on the goal it goes quiet until the next bit of work. A break (`rest`) stops that, pauses the streak and moves the goals' dates along.

## Records

Everything is kept as records in `data.game`, a dictionary from key to value, and travels with the same sync as the rest ([sync-v2.md](https://github.com/Priyansh-Singh/Orbit/blob/main/docs/sync-v2.md)). An Orbit from before the game doesn't know these kinds and leaves them alone.

| Key | Value |
| --- | --- |
| `game/start/<day>` | `true`. Nothing before this day is paid |
| `price/<task>` | `{ p, by: claude, you or gemini, why, t: the words it's for, m: minutes, big? }` |
| `type/<id>` | a kind of task of someone's own, or a changed price for one on the list: `{ p, m?, why?, by, name?, words? }` |
| `earn/<day>\|<task>` | what was paid: `{ p, n: words, m: minutes, k?: kind, r?: rough, b?: big day, f?: felt 1 or -1, s?: share done, g?: goal, said?, t?: minute it was ticked }`. `earn/<day>\|challenge` is the challenge |
| `bar/<day>` | from the game master: `{ p, why, small: { say, task }, challenge: { say, p, task } }` |
| `cut/<day>`, `more/<day>` | "Too much today" and "Give me more" were tapped |
| `goal/<id>` | `{ title, emoji, kind: planet, moon or comet, measure, made, due?, dueSet?, word?, of?, share?, target?, unit?, per?, woke? }` |
| `end/<id>` | `{ how: done, asleep or flown, day }` |
| `far/<id>` | how far a goal is: `{ done: 0 to 100, left?: hours, from?, to?, why, by, day }` |
| `link/<task>` | the goal a task is for |
| `tally/<goal>/<id>` | the day something was counted |
| `level/<n>`, `stage/<goal>/<n>` | the day it was reached |
| `probe/<key>` | what it found: `{ k: kind, d: direction, s: seed, a: angle, p: place, z: zone, g: goal, day, at: order, from: the week's best thing }` |
| `seen/<news>` | that piece of news was looked at. `seen/note/<day>` is the check-in |
| `rest/<from>` | a break: `{ to? }` |
| `note/<day>`, `idea/<day>\|<id>` | the check-in, and what was done with its ideas |
| `moved/<task>` | how often it was put off |
| `time/<day>\|<task>` | real minutes on the focus timer |
| `block/<day>\|<task>` | what got in the way |
| `guide/prices`, `guide/you` | what Claude writes down for Gemini, and for itself |

## The code

- `rules.ts`: `settle(input)` works out the records that follow from the plan, and running it twice changes nothing. `act(input, action)` is one thing a person does. `view(input)` is everything the screens show.
- `sheet.ts`: the day sheet that Claude reads at night, as text.
- `index.ts`: the same three with JSON text in and out, for the iPhone app (JavaScriptCore) and the skill (Node).
- `planet/`: the planet's own page, drawn with WebGL. The Windows app shows it in a frame, the iPhone in a web view.

After a change in `src/game/` or `planet/`, build the copies that the others use:

```
node planet/build.mjs <folder of the iPhone repository> <folder of the orbit-planner skill>
```

It writes `public/planet.html` and `public/planet.js` here, `Orbit/Resources/Game/game.js` and `planet.html` for the iPhone, and `scripts/game.js` for the skill. Then run both apps' tests.
