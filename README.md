# Workout Tracker

[![CI](https://github.com/tzehon/workout-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/tzehon/workout-tracker/actions/workflows/ci.yml)

## Rings & Running

The app opens on **Train**, home of Rings & Running. Choose three 30-minute weekday sessions and a 60-minute weekend session, with alternating A/B progressions. Preview 87 exercises, set ring marks, use the timer and review your reps or seconds. Guided sessions share History and Progress with the original programme.

On the standard plan, Monday and Friday use bar pull-ups in Week A. Week B uses bar chin-ups on Monday and ring chin-ups on Friday. Both days end with five minutes of pancake mobility. Sunday starts with 20 minutes of progressive pancake work, then a five-minute walk, 30 minutes of cardio and a five-minute cool-down. Choose **Original routine** on Sunday for 10 minutes of mobility, a five-minute walk and a 40-minute run.

Plans and logs stay on the phone. Videos stream on demand. See [guided setup](docs/setup.md#guided-training-on-iphone) for the optional Lock Screen timer, notification alerts and Apple Health export.

Open an exercise to see **Previous sets and notes**. Matching history from the original program appears automatically. Use **Use last** to reuse reps or seconds and **Use previous note** during review to copy the latest exercise note into an empty field.

## Original program

**More → Today** opens the original rings program. Use **More → Edit workouts** to change it. Its rotation runs independently of Train.

## Rings & Running

The **Train** tab adds an independent guided plan. Choose three 30-minute weekday sessions and a 60-minute weekend session, with alternating A/B progressions. Preview 87 exercises, set ring marks, use the timer and review your reps or seconds. Guided sessions share History and Progress with the original programme.

On the standard plan, Monday and Friday use ## Features

- **Today**: shows which week you're on, what's done, and what's up next. A week only ends
  once all four of its workouts are finished, in any order, so a busy week never puts you out of step.
- **Logging**: reps or seconds per set, with last session's numbers as placeholders and a
  "Use last" button. You can add or remove sets, change ring height, and write notes per exercise and per workout.
- **Change a workout on the day**: each exercise's ⋯ menu can swap it for another library
  exercise or remove it, and **Add Exercise** adds one. This changes that session only, never the program.
- **History**: finished workouts by month. Tap one to edit it; swipe to delete.
- **Progress**: a chart of best set or total for each library exercise. *Tricep Dip* in Push 1
  and Push 2 share a chart, and a renamed or swapped-in exercise keeps its history.
- **Exercise library** (More → Exercise Library): every exercise once, with its measure,
  L&R, cue and a default prescription. Workouts and sessions pick exercises from it, and you can
  create a new one straight from the picker by typing its name. Renaming one renames it across the program.
- **Program**: edit workouts, which week each belongs to, and their exercises (sets, reps,
  rest, tempo, rings, cue, superset label). Edits apply to future workouts only.
- **Imported history**: the Notion *Progression* column is loaded as past sessions, marked
  "Imported". They appear in History and charts but don't count toward the rotation.
- **Light & dark mode**: follows the phone by default. More → Appearance switches between
  System, Light and Dark, and the choice is remembered. The icon has light, dark and tinted
  versions for the iOS home-screen styles.

## Quick start

```bash
brew install xcodegen
make test          # generate project, run unit + UI tests
open WorkoutTracker.xcodeproj
```

See [docs/setup.md](docs/setup.md) for running on your iPhone, and
[docs/architecture.md](docs/architecture.md) for how it works.

Guided sessions support the full exercise library. Find native backups under **More → Backup & Restore**. See [backup and recovery](docs/setup.md#personal-exercises-and-full-backups) before replacing data.
