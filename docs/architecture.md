# Architecture

SwiftUI + SwiftData, iOS 18, Swift 6 with main-actor default isolation. No third-party dependencies.

```
WorkoutTracker/
  App/      WorkoutTrackerApp.swift   container, seeding, tab bar
  Models/   Models.swift              SwiftData @Model types
  Logic/    RotationEngine.swift      pure A/B week rotation
            WeekOrder.swift           per-week order of workouts on Today
            SessionLogic.swift        start/finish sessions, add/swap/remove exercises, last performance, progress series, formatting
            ExerciseLibrary.swift     link exercises to the library, rename sync, add to program
  Seed/     SeedProgram.swift         Notion program data, progression parser, seeder
  Views/    Today, WorkoutPreview, Session, History, ProgressTab, Program, Library, Theme
WorkoutTrackerTests/                  Swift Testing: rotation, week order, seed, sessions, progress, library, Flexibility + Pancake upgrade
WorkoutTrackerUITests/                XCUITest: end-to-end flow, reordering, session editing, appearance, screenshot capture
```

## Layers

```mermaid
flowchart TD
    subgraph Views["Views (SwiftUI)"]
        More[MoreView] --> Today[TodayView]
        Preview[WorkoutPreviewView]
        Session[SessionView]
        History[HistoryView]
        Progress[ProgressTabView]
        More --> Program[ProgramView]
        Library[LibraryView + LibraryPicker]
    end
    subgraph Logic["Logic (pure Swift, unit tested)"]
        Rotation[RotationEngine]
        Factory[SessionFactory]
        Lookup[PerformanceLookup]
        Series[ProgressSeries]
        Lib[ExerciseLibrary]
    end
    subgraph Data["Data (SwiftData)"]
        Models[(Templates / Library / Sessions / Resets)]
        Seeder[Seeder + SeedProgram]
    end

    Today --> Rotation
    Preview --> Factory
    Preview --> Lookup
    Session --> Factory
    Session --> Lookup
    Progress --> Series
    Program --> Models
    Program --> Library
    Session --> Library
    Library --> Lib
    Seeder --> Lib
    Views -- "@Query" --> Models
    Logic --> Models
    Seeder --> Models
```

Views read data with `@Query` and pass plain arrays into the logic types. The logic types never
fetch, so they can be tested with in-memory containers or plain values.

## Data model

```mermaid
erDiagram
    WorkoutTemplate ||--o{ ExerciseTemplate : "exercises (cascade)"
    WorkoutSession ||--o{ SessionExercise : "exercises (cascade)"
    SessionExercise ||--o{ SetEntry : "sets (cascade)"
    WorkoutTemplate ||..o{ WorkoutSession : "templateID (soft link)"
    ExerciseTemplate ||..o{ SessionExercise : "exerciseTemplateID (soft link)"
    LibraryExercise ||..o{ ExerciseTemplate : "libraryID (soft link)"
    LibraryExercise ||..o{ SessionExercise : "libraryID (soft link)"

    WorkoutTemplate {
        UUID id
        String name
        Int order
        String colorName
        Bool inWeekA
        Bool inWeekB
        Int weekAPosition "optional"
        Int weekBPosition "optional"
    }
    LibraryExercise {
        UUID id
        String name
        String unitRaw
        Bool perSide
        String cue
        String notes
        String setsText
        Int plannedSets
        String targetText
        String restText
        String tempo
        String ringSetting
    }
    ExerciseTemplate {
        UUID libraryID
        String name
        String groupLabel
        String setsText
        Int plannedSets
        String targetText
        String unitRaw
        Bool perSide
        String restText
        String ringSetting
        String tempo
        String cue
    }
    WorkoutSession {
        UUID templateID
        String templateName
        Date startedAt
        Date finishedAt
        Bool isImported
        String note
    }
    SessionExercise {
        UUID exerciseTemplateID
        UUID libraryID
        String name
        String ringSetting
        String note
    }
    SetEntry {
        Int order
        Int value
    }
    RotationReset {
        Date date
        Int weekRaw
        Int weeksCompleted
    }
```

Design decisions:

- **Snapshots, not references.** A session copies each exercise's name and prescription when it
  starts. Editing or deleting a workout under More → Edit workouts never rewrites history. The link back
  (`templateID`, `exerciseTemplateID`) is a soft UUID used only for "last time" lookups and rotation.
- **Prescriptions stay as written.** `setsText` / `targetText` / `restText` are strings (`"3-4"`,
  `"2:00-3:00"`, `"Self directed"`) so every Notion cell fits. `plannedSets` (the lower bound of
  the sets range) is the only number derived from them; it sets how many rows a new session starts with.
- **`SetEntry.value == nil`** means "not logged yet". Empty rows are ignored by history and charts.
- **One library entry per exercise.** `LibraryExercise` owns the name, unit and per-side, and
  holds a default prescription. Program slots and logged exercises link to it with a soft
  `libraryID`. Renaming in the library is synced onto program slots; sessions keep their snapshot
  name but still chart together when their measure and per-side settings match. `ProgressSeries` groups by `libraryID`, unit and per-side setting.
- **Session edits stay in the session.** Adding, swapping or removing an exercise mid-workout
  changes only that `WorkoutSession`. A swapped exercise takes the library defaults, keeps its
  slot (order, group label), drops `exerciseTemplateID`, and gets fresh set rows. "Last time"
  then comes from the library exercise's history.

## Week rotation

The current week is **never stored**. It's recomputed from history every time, so deleting or
editing a session always gives a consistent answer.

```mermaid
stateDiagram-v2
    [*] --> WeekA
    WeekA --> WeekA: finish a Week A workout (not yet done)
    WeekA --> WeekB: last of Push 1 / Pull 1 / Legs / Flexibility 1 finished
    WeekB --> WeekB: finish a Week B workout (not yet done)
    WeekB --> WeekA: last of Push 2 / Pull 2 / Legs / Flexibility 2 finished
    WeekA --> WeekB: manual "Switch to Week B"
    WeekB --> WeekA: manual "Switch to Week A"
```

`RotationEngine.state(for:)` folds over events sorted by date:

| Event | Effect |
|-------|--------|
| Finished, non-imported session of a workout in the current week, not yet done | mark done; if the week is complete → flip week, clear done |
| Finished session not in the current week, or a repeat | ignored (still in History) |
| `RotationReset(week, weeksCompleted?)` | jump to that week with nothing done; optionally restart the week count |
| Imported or unfinished session | not an event |

Legs is in both weeks, and each week needs its own Legs session.
`RotationState.weekStartedAt` records the event that began the current week.

### Week order

Each week has its own order, set with **Reorder** on Today (drag rows in "This week" or
"Next"). `WeekOrder.members(of:in:)` sorts a week's workouts by `weekAPosition` /
`weekBPosition`; workouts without a position (an untouched week, or one added to the week
later) follow in program `order`. The order only decides the list and "Up next"
(`RotationEngine.nextUp`); the rotation treats each week as a set, so reordering never
changes which week you're in or what's done.

## Logging a workout

```mermaid
sequenceDiagram
    actor User
    participant Today as TodayView
    participant Preview as WorkoutPreviewView
    participant Factory as SessionFactory
    participant Session as SessionView
    participant Store as SwiftData

    User->>Today: tap workout
    Today->>Preview: push .preview(template)
    Preview->>Store: @Query sessions → PerformanceLookup "Last: 9, 8, 8"
    User->>Preview: Start Workout
    Preview->>Factory: start(template)
    Factory->>Store: insert WorkoutSession + snapshot exercises + empty sets
    Preview->>Session: replace route with .session(session)
    User->>Session: type reps (saved on every keystroke)
    User->>Session: Finish
    Session->>Factory: finish(session) → finishedAt = now
    Session-->>Today: dismiss, then @Query recomputes rotation
```

An unfinished session appears under **In progress** on Today, so closing the app mid-workout loses nothing.

## Seeding

`Seeder.prepare` runs at every launch:

```mermaid
flowchart TD
    Launch([App launch]) --> Seeded{didSeedProgram.v1?}
    Seeded -- no --> Seed[seed: seven workouts + imported progression, set both keys]
    Seeded -- yes --> Flex{didReplacePancakeWithFlexibility.v1?}
    Seed --> Link
    Flex -- no --> Replace[insert Flexibility 1/2, delete Pancake + its library entries, RotationReset after weekStartedAt]
    Flex -- yes --> Link
    Replace --> Link[ExerciseLibrary.linkUnlinked]
```

The seed inserts the seven workouts from `SeedProgram` and turns each exercise's Notion progression
lines into imported `WorkoutSession`s, one per line index per workout. Push 2 and Legs are the only
workouts with progression data.

Installs from before Flexibility get Pancake (both weeks) replaced once by Flexibility 1 (Week A)
and Flexibility 2 (Week B). Each takes Pancake's place in its week's order. Library entries that
only Pancake used are deleted; Tailor's Pose is kept because Flexibility reuses it, and logged
Pancake sessions stay in History. Because the rotation is replayed with today's week membership,
changing a week's members would leave every past week unfinished and jump back. The upgrade
computes the state first and records a `RotationReset` 1 ms after `weekStartedAt`, carrying
`weeksCompleted`, so the current week and what's done in it stay the same (a Pancake done this
week no longer counts, so that week still needs its Flexibility).

`linkUnlinked` gives every program and logged exercise without a `libraryID` a library entry,
matching by name (case-insensitive). Program exercises are visited in program order, so the first
slot sets the library defaults.

## Testing

| Suite | Covers |
|-------|--------|
| `WeekOrderTests` | defaults to program order, moving one week leaves the other alone, order is saved, "Up next" follows it, reordering doesn't change the rotation, a workout added later goes last |
| `RotationEngineTests` | start state, partial weeks, flip after a full week, any order, week start date, reset carrying week count, full cycle, late weeks, off-week and repeat workouts, Legs per week, unsorted events, resets, empty program |
| `AppearanceTests` | System doesn't override, Light/Dark map to colour schemes, stored raw values stay stable |
| `SeedAndSessionTests` | progression parsing, seed matches Notion, week membership, imported sessions (values, order, dates), seed-once, imported sessions not moving rotation, session snapshots, add/remove sets, finish → rotation, last-performance rules, progress merging, formatting |
| `FlexibilityTests` | Flexibility 1/2 match Notion, shared exercises share a library entry, each week needs its own Flexibility, Pancake upgrade keeps your place (mid-cycle, Pancake done this week, first week), takes Pancake's place in each week's order, deletes Pancake and its library entries (keeping ones used elsewhere and history), runs once and respects deletion |
| `ExerciseLibraryTests` | one entry per name, idempotent linking, defaults from first slot, linking older stores, create dedupes, rename flows to program not history, add/swap/remove in a session, swapped exercise charts with library history |
| `WorkoutFlowUITests` | Today starts on Week A with Flexibility 1 (Flexibility 2 next week); logging Push 1 moves to "1 of 4 done" and shows in History; imported progression is charted |
| `ReorderUITests` | dragging Legs above Pull 1 moves the row and the summary line, next week unchanged |
| `SessionEditingUITests` | swap in a session (shows library history), swap with logged sets asks first, remove + add leaves the program unchanged, create an exercise from the picker |
| `LibraryUITests` | renaming in the library updates the program |
| `AppearanceUITests` | Dark / Light / System change the screen (measured by screenshot brightness); the choice survives a relaunch |
| `ScreenshotTests` | opt-in screen capture (`make screenshots`) |

## Guided training

The default **Train** tab uses a separate sequence of guided slots. It leaves the existing editable programme, manual resets, order and imported progress in place. The site snapshot ships as a JSON resource with exercise IDs, cues, strap marks, targets, tempo, variations, video IDs and timing blocks. No JavaScript or remote schedule is required at runtime.

```mermaid
flowchart TD
    Catalog[Bundled plan] --> Schedule[Train]
    Preferences[Marks and substitutions] --> Schedule
    Schedule --> Draft[GuidedRun]
    Draft --> Clock[Deadline clock]
    Clock --> Alerts[Local alerts]
    Clock --> Widget[Live Activity]
    Draft --> Review[Review sets]
    Review --> History[WorkoutSession]
    History --> Charts[Existing exercise charts]
    History --> Week[Derived guided week]
    Week --> Schedule
    History --> Metrics[Distance and reach]
    History -->|Explicit export| Health[Apple Health]
```

- For Sunday, the bundled standard, run/walk and incline plans supply the cardio portion. `GuideCatalog.plan` uses the guided week to place timed pancake blocks before the walking warm-up. Classic remains self-contained. Optional step reps apply only to the programmed movement, so a draft preserves its targets and a library swap keeps its own prescription.
- `GuidedPlan.swift` expands blocks and rounds into indexed intervals. The run snapshot holds its own interval durations, choices, notes and marks. The clock consumes elapsed wall time, including missed boundaries, and excludes time spent paused. Skipping saves only elapsed time.
- `GuideCache` stores preferences and one resumable run locally. A guided finish saves once per run ID. The original rotation ignores these sessions because their template ID is nil. Guided weeks advance from distinct completed day indices. Repeats and partial workouts do not fill another slot. Week nine starts a new A rotation.
- `GuidedHistory` links an existing compatible library row by stable guide key, or initially by matching name, unit and side. New exercises get their own library row when first logged. Optional fields and default values support existing stores. Session rows retain their logged prescriptions even after later configuration changes.
- `Shared/GuideActivity.swift` defines the app and widget contract. The extension displays countdown data only. Exercise logs, notes and measurements never enter the Live Activity.
- `GuidedPlanTests` checks resources, time budgets, session recovery, programme isolation and progression. `GuidedTrainingUITests` covers the native timer and partial-session path.

The optional file importer uses a separate ModelContext with autosave disabled. It only saves after validating the batch. The UUID from each site row prevents repeated imports, and imported sessions never advance either programme.

### Library swaps and data continuity

On launch, after library linking, `GuidedHistory.linkExistingExercises` assigns missing guide keys to unambiguous matches by original library name, then display name, with matching units and side counts. Existing guide keys and custom UUIDs take priority. The guide reads finished snapshots in place, including imports, so no extra sessions enter either rotation. Orphaned Pancake snapshots can match a built-in move by name even after its library entry was removed. Notes-only sessions do not displace last logged sets.

A guided library choice stores the library UUID. Train snapshots that entry into the current interval and matching future unlogged intervals. Logging reuses its library ID for Progress. Changes to the library are picked up for new workouts. A missing saved choice falls back to the programmed movement.

```mermaid
flowchart TD
    DB[Seven SwiftData models] --> File[Versioned backup]
    Preferences[Appearance, timer and settings] --> File
    File --> Check[Checksum and relationship checks]
    Check --> Preview[Review and confirm]
    Preview --> Undo[Protected local undo file]
    Undo --> Save[Save replacement in a separate context]
    Save --> Reload[Apply settings and rebuild tabs]
```

Restore writes the new safety copy to an inactive file before replacing the database. Only a successful save switches the active undo file and retires the old one. A failed save leaves the prior recovery copy and preferences intact.

Set reuse preserves blank positions in both the timer and review. Charts and progression use only logged values. Guided logs keep the movement’s prescribed unit and side setting even if the linked library entry changes.

BackupRows preserves scalar fields, soft links and parent UUIDs. Keep prior formats readable when changing schemas. OriginalStore freezes the model layout at 91cc88f for the disk upgrade test. The test reopens the same file with the current schema and runs launch preparation before checking notes, IDs, set values and progress.
