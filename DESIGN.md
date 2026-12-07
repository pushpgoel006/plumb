# Plumb — design notes

Working name: **Plumb**, as in a plumb line. The app checks whether your body is straight and your joints bend far enough, then counts the reps that did.

## Who it is for and what it has to do

- **Users:** people training push-ups, squats and pull-ups at home or in a gym, with a phone propped on the floor 1–2 m away.
- **Main job:** count honest reps and say, in plain words, what went wrong with the ones that didn't count.
- **Second job:** show progress week over week.

The defining constraint: during a set, the user reads the screen **from a body length away, mid-effort**. That drives the type, the colors and the layout.

## Palette

The colors come from the gym itself: chalk, rubber flooring and the yellow tape that marks lifting platforms.

| Token | Hex | Role |
|---|---|---|
| `chalk` | `#EDEFEC` | App background. A cool magnesium-chalk grey, deliberately not cream |
| `slate` | `#1C2B33` | Ink, text, primary surfaces, the live screen's frame (rubber floor) |
| `graphite` | `#5B6870` | Secondary text, inactive marks |
| `rule` | `#C9CFCC` | Hairlines, inactive chart bars, partial reps |
| `tape` | `#FFC31F` | **The single accent.** Platform-tape yellow: skeleton, depth zone, the one primary button per screen |
| `fault` | `#D9442E` | Semantic only: form faults. Never decoration |

Yellow is only used as a fill with slate text on top (≈11:1 contrast), never as text on chalk.

## Typography

- **Big Shoulders Display** (display, numerals): a condensed face drawn from Chicago street signage. The live rep counter is 132 pt and readable from across a room. Condensed numerals let three-digit counts fit beside the angle dial.
- **Atkinson Hyperlegible** (body): made by the Braille Institute for legibility at a distance and in poor conditions, which suits a sweaty glance from the floor.

| Style | Font | Size / line-height | Use |
|---|---|---|---|
| counter | Big Shoulders 800 | 132 / 0.85 | Live rep count |
| display | Big Shoulders 800 | 56 / 0.95 | Screen headline |
| title | Big Shoulders 700 | 34 / 1.0 | Exercise names, set results |
| heading | Atkinson 700 | 20 / 1.3 | Section headings |
| body | Atkinson 400 | 17 / 1.45 | Running text |
| small | Atkinson 400 | 14 / 1.4 | Secondary lines |

Everything is sentence case. No all-caps labels, no eyebrow labels, no monospace.

## Tokens

- **Spacing** on a 4-pt base: 4, 8, 12, 16, 24, 32, 48, 64.
- **Radii by hierarchy, not one radius for everything:** controls 6, bottom sheets 20, list rows and charts 0.
- **Strokes:** hairline 1, emphasis 2. **No drop shadows.** Depth comes from slate-on-chalk contrast.

## Layout

All screens are left-aligned on a single column with 24-pt gutters. There is no card grid: lists are full-width rows separated by hairlines, and each screen sets its own density.

```
Train (home)                 Live set                      Set summary
┌──────────────────────┐     ┌──────────────────────┐      ┌──────────────────────┐
│ Thursday 26 November │     │ ✕   Push-up       ⟲  │      │ Push-up              │
│                      │     │ ▌Hips are sagging    │      │ 14 reps              │
│ 42 reps              │     │                      │      │ 2 short of full      │
│ this week.           │     │    camera + yellow   │      │ range. 41 seconds.   │
│ Last set: 14 push-   │     │    skeleton          │      │                      │
│ ups, 3 days ago.     │     │                      │      │ Rep by rep           │
│──────────────────────│     │──────────────────────│      │ ▮▮▮▯▮▮▮▮▯▮▮▮▮▮▮▮     │
│ Push-up     best 18 ›│     │ 14        ╭──╮       │      │──────────────────────│
│ chest, triceps       │     │ reps     ╱ 92°╲      │      │ What to work on      │
│──────────────────────│     │ 2 short   elbow      │      │ Hips sagged   3 reps │
│ Squat    no sets yet›│     │ [   Finish set     ] │      │──────────────────────│
│──────────────────────│     └──────────────────────┘      │ [ Another set ] Done │
│ Pull-up      best 6 ›│                                   └──────────────────────┘
└──────────────────────┘
```

- **Train** is airy. One big sentence about this week, then exercise rows.
- **Live set** is dense and dark. The camera is full-bleed, with a solid slate control panel at the bottom (no gradient scrim). The rep count and the angle dial are the only large elements.
- **Summary** is a mid-density list: a result sentence, a rep-by-rep bar strip, and the faults.
- **Progress** has a single weekly chart and a ruled list of sets.

## The one memorable element

**The angle dial.** A half-circle gauge on the live screen shows the joint angle the app is measuring, with the "deep enough" zone in tape yellow. The needle turns yellow when you're in the zone. It makes the counting rule visible, so the user knows why a rep did or didn't count. Everything else stays quiet.

## Interactions

- **Rep counted:** short haptic tick, the count is spoken aloud, and the number updates. No celebratory animation.
- **Short rep:** a "short" tally increments, and a cue appears saying how to fix it ("Go lower — elbows to 90°").
- **Form fault:** a chalk banner with a red edge shows one cue at a time for 2.5 s, also spoken.
- **Body not in view:** the counter pauses and says what to change ("Step back until your feet are in view").

## Copy rules

- Plain verbs and sentence case. Buttons name the action: "Start counting", "Finish set", "Another set".
- Cues are physical instructions, not judgments ("Squeeze your glutes to lift your hips").
- Empty states say what to do next.
- No hype words.

## What was revised after review

- **Dark background with a bright accent everywhere:** rejected as the common fitness-app default. The shell is light chalk, and only the live screen is dark, because the camera needs it.
- **Barlow Condensed:** rejected as the go-to "sporty" font. Big Shoulders has a specific signage origin.
- **Stat cards on home:** replaced by one sentence ("42 reps this week.").
