# Plumb

Counts push-ups, squats and pull-ups with the phone camera, checks form, and tracks progress. Pose detection runs on the phone (Google ML Kit, BlazePose model). No video is saved, only the numbers each rep produces.

Design decisions are in [DESIGN.md](DESIGN.md).

## Run it

Flutter is installed at `C:\flutter`. Add `C:\flutter\bin` to your PATH, or run from this folder:

```powershell
C:\flutter\bin\flutter.bat run
```

To install on a real Android phone:
1. Turn on **Developer options → USB debugging**.
2. Plug the phone in.
3. Run the command above.

The emulator's camera isn't good enough for pose detection, so test on a real phone.

iOS builds need a Mac with Xcode. Before the first iOS build, set `platform :ios, '15.5'` in `ios/Podfile`, which ML Kit needs.

## Tests

```powershell
C:\flutter\bin\flutter.bat test
```

The tests feed synthetic pose frames into the rep counter. They cover full reps, short reps, wobbles at the top, sagging hips, missed lockout and the body leaving the frame.

## How the code is laid out

```
lib/
  engine/          Pure Dart, no Flutter. Unit-tested.
    geometry.dart    Joint angles, line offsets
    pose.dart        Joints, sides, one frame of landmarks
    smoothing.dart   One Euro filter for angle jitter
    exercise.dart    ExerciseSpec, FormRule, Fault
    exercises.dart   Push-up, squat, pull-up: thresholds, form rules, cues
    rep_counter.dart State machine: top → lowering → rising → top
  vision/          Camera + ML Kit → PoseFrame, skeleton overlay
  data/            SQLite: sets and per-rep records
  theme/           Design tokens and type scale
  ui/screens/      Train, Setup, Live, Summary, Progress
  ui/widgets/      Angle dial, rep strip, weekly bars, placement diagram
```

### Adding an exercise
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

## Next phases
- Tune the angle thresholds on real recordings of your own reps.
- Bundle the two fonts as assets so the first launch works offline. They're downloaded on first run right now.
- Backend sync: FastAPI + Postgres, with accounts.
- AI weekly insights built from the stored rep data.
