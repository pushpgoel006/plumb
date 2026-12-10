# Plumb

A gym and diet tracker for Android, built with Flutter. Log your lifts, count reps with the phone camera, see which muscles you trained on a 3D body, track protein and calories, and ask an AI coach about your own data.

Everything is stored on the phone. The camera's pose detection runs on the device, and no video is saved: only the numbers each rep produces. The AI features are optional and use your own Groq key.

Design decisions are in [DESIGN.md](DESIGN.md).

## What it does

**Workout**
- 172 exercises in 8 groups (chest, back, shoulders, arms, legs, core, cardio, full body), each with a drawn icon.
- Each exercise logs the right numbers: weight and reps for lifts, time and distance for cardio, seconds for planks, and reps only for bodyweight core moves.
- Drop sets, per-hand weights for dumbbells, and "last time" hints.
- Routines you save or have the AI build, a training split, and a "what should I train today?" suggestion.
- Progressive overload targets and a rest timer while you run a routine.
- Voice logging: say "80 for 8, then 70 for 10".

**Camera rep counter**
- Counts and scores reps for push-ups, squats, pull-ups, bicep curls, shoulder press, lateral raises, bent-over rows and Romanian deadlifts.
- Spoken form cues, short-rep detection and a fatigue warning.
- A 3D guide figure shows each movement.
- Progress → Camera shows your form score, rep-by-rep quality, depth, tempo and the main thing to fix.

**Progress and recovery**
- A 3D muscle model shows what you trained by day, week or month, and how recovered each muscle is.
- Strength trends per lift, grouped by muscle, with estimated one-rep max and records.
- Weekly goal streak and a weekly report with coach points.

**Diet**
- Protein, calories, carbs and fat per meal, against your targets.
- About 7,400 foods: Indian dishes (INDB) and USDA foods. Plus barcode scanning and an online search of packaged foods through Open Food Facts.
- Describe a meal in words or by voice, and the AI matches it to foods in the list.
- Saved meals, your own foods and a bodyweight trend.

**Also**
- Gym reminders from Bob, the app's plumb bob, with a different line each time, plus nudges when a streak is at risk.
- A home-screen widget with protein, calories and training rings.
- Light and dark mode.
- Backup and restore to a file.

## AI features (optional)

The coach chat, plan builder, meal parser, voice logging, workout recaps and weekly reports run on [Groq](https://console.groq.com). Paste your own API key in **Settings → AI**. It's stored encrypted on the phone. No key is built into the app or this repo, and without one the app works fully, minus these features.

Models: `openai/gpt-oss-120b` for coaching and reports, `openai/gpt-oss-20b` for quick tasks, `whisper-large-v3-turbo` for speech.

## Run it

Flutter is installed at `C:\flutter`. From this folder:

```powershell
C:\flutter\bin\flutter.bat run
```

To install on a real Android phone:
1. Turn on **Developer options → USB debugging**.
2. Plug the phone in.
3. Run the command above.

Test on a real phone: the emulator's camera isn't good enough for pose detection.

### Release build

```powershell
C:\flutter\bin\flutter.bat build apk --release
```

Then install it on the plugged-in phone:

```powershell
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

If the build fails on a CMake error on this machine, remove the Python `Scripts` folder from `PATH` for that shell (a pip-installed `cmake` shadows Android's).

The Android build needs `compileSdk 37` and core library desugaring, for the notification package. Both are already set in `android/app/build.gradle.kts`.

iOS builds need a Mac with Xcode (or a cloud Mac such as Codemagic) and an Apple developer account. Before the first iOS build, set `platform :ios, '15.5'` in `ios/Podfile`, which ML Kit needs.

## Tests

```powershell
C:\flutter\bin\flutter.bat test
```

The tests cover:
- the rep counter, fed synthetic pose frames: full and short reps, wobbles at the top, sagging hips, missed lockout, the body leaving the frame
- strength trends and overload targets, recovery, and the training split suggestions
- diet totals and targets, food search and the food list's data
- AI prompts and parsing, against a fake Groq
- reminder schedules and Bob's line picking
- the sets editor, set fields per exercise, and that every exercise has an icon

## How the code is laid out

```
lib/
  engine/      Pure Dart, no Flutter. Unit-tested.
               Pose geometry, smoothing, the rep counter state machine,
               camera exercise specs, fatigue, and the 3D guide's poses.
  vision/      Camera + ML Kit → pose frames, and the skeleton overlay.
  gym/         Exercise catalog, the fields each exercise logs, muscles,
               recovery, strength trends, overload, splits, suggestions,
               streaks and the form coach.
  diet/        Food catalog and search, targets, the food log, insights,
               Open Food Facts.
  ai/          Groq client and every AI feature: coach, plans, meal parser,
               voice, recaps, weekly reports.
  reminders/   Gym reminders and Bob's lines.
  data/        SQLite store (workouts, sets, routines, food, photos),
               units and backup.
  theme/       Palette, type scale and spacing.
  ui/screens/  Today, Progress, Workout, Diet, Settings, camera screens,
               routines, reports.
  ui/widgets/  Shared pieces: log sheet, sets editor, exercise icons,
               3D anatomy model, cards, charts.
assets/
  food/        foods.json and its sources (SOURCES.md)
  models/      muscles.glb, the 3D anatomy model
tool/food/     build_foods.py, which builds foods.json from INDB and USDA data
tools/anatomy/ Scripts used to prepare the 3D model
```

The SQLite database is at version 9. Each version's changes are added in `WorkoutStore.open` (`lib/data/workout_store.dart`), so existing data upgrades in place.

### Adding a gym exercise

1. Add a `GymExercise` to `lib/gym/gym_catalog.dart`: id, name, group, equipment, main and helper muscles.
2. If it isn't logged as weight and reps, add it to `_byId` in `lib/gym/set_fields.dart`.
3. Its icon is picked automatically from its name and group. To choose the pose yourself, add it to `_poses` in `lib/ui/widgets/exercise_icon.dart`.

### Adding a camera exercise

Add an `ExerciseSpec` to `lib/engine/exercises.dart` and list it in `exercises`. It needs:
- the three joints to measure
- a start angle and a target angle. If the target is smaller, the joint closes (push-up, curl); if it's larger, the joint opens (press, raise)
- the form rules, with their spoken cues, plus an optional minimum tempo
- `howTo` steps and a `DemoMotion` (two `MannequinPose`s) for the 3D guide

The 3D guide figure (`lib/engine/mannequin.dart`, drawn by `lib/ui/widgets/mannequin_stage.dart`) is posed by joint angles, so a new exercise needs no 3D files.

### How a rep is counted

1. The tracked joint leaves the straight position (`extended`).
2. It bends to at least `bent`.
3. It straightens back to `extended`.

If the user turns back before step 2, it's a short rep. If they go back down without straightening, that's also a short rep (missed lockout). Form faults are recorded on each rep. A fault lowers the rep's score, but the rep still counts, except a fault marked `blocksRep`, such as chin below the bar on a pull-up.

### Rebuilding the food list

`tool/food/build_foods.py` reads the INDB spreadsheet and the USDA SR Legacy and FNDDS downloads, then writes `assets/food/foods.json`. Sources are listed in `assets/food/SOURCES.md`.

## Later

- Streak repair as a paid feature (needs Google Play billing).
- An iOS release.
- Tune the camera's angle thresholds on more real recordings.
- Bundle the two fonts so the first launch works offline. They're downloaded on first run right now.
