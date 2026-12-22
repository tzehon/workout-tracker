# Workout Tracker

[![CI](https://github.com/tzehon/workout-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/tzehon/workout-tracker/actions/workflows/ci.yml)

## Rings & Running

The app opens on **Train**, home of Rings & Running. Choose three 30-minute weekday sessions and a 60-minute weekend session, with alternating A/B progressions. Preview 87 exercises, set ring marks, use the timer and review your reps or seconds. Earlier workouts stay in History and Progress.

On weekdays, **Site plan** starts with strength work. Two accessory sets follow the upper-body exercises, with a minute for each set and a minute to rest after each. These four minutes replace the general warm-up. Prepare your shoulders and wrists before starting the timer.

Monday and Friday use bar pull-ups in Week A. Week B uses bar chin-ups on Monday and ring chin-ups on Friday. Both days end with five minutes of pancake mobility. Sunday starts with 20 minutes of progressive pancake work, then a five-minute walk, 30 minutes of cardio and a five-minute cool-down. Choose **Classic format** on Sunday for 10 minutes of mobility, a five-minute walk and a 40-minute run.

Plans and logs stay on the phone. Videos stream on demand. See [guided setup](docs/setup.md#guided-training-on-iphone) for the optional Lock Screen timer, notification alerts and Apple Health export.

Open an exercise to see **Previous sets and notes**. Matching history from the original program appears automatically. Tap **Use last** to reuse reps or seconds and **Use previous note** during review to copy the latest exercise note into an empty field.

## Your training data

- **History** groups completed workouts by month. Open an entry to edit it. Older unfinished workouts are under **Unfinished**. Resume a saved timer on **Train**.
- **Progress** charts the best set and total for each exercise. Sets with different units or side counts stay separate.
- **More → Exercise Library** lets you edit personal exercise notes and defaults or add movements for guided swaps.
- **More → Appearance** switches between System, Light and Dark.

Rings & Running is the only active program. The previous program's templates remain in backups. Its sessions and imported Notion progression stay available without advancing your guided week.

## Quick start

```bash
brew install xcodegen
make test          # generate project, run unit + UI tests
open WorkoutTracker.xcodeproj
```

See [docs/setup.md](docs/setup.md) for running on your iPhone, and
[docs/architecture.md](docs/architecture.md) for how it works.

Guided sessions support the full exercise library. Find native backups under **More → Backup & Restore**. See [backup and recovery](docs/setup.md#personal-exercises-and-full-backups) before replacing data.
