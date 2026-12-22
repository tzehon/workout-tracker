# Setup

## Requirements

- macOS with Xcode 26 or newer (tested with Xcode 27.2, iPhone 17 Pro on iOS 27.2)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- iOS 18.0+ on the device

The Xcode project is **generated** from `project.yml` and is not committed. Run
`make project` (or any other `make` target) after cloning and after editing `project.yml`.

## Make targets

| Command | What it does |
|---------|--------------|
| `make project` | Generate `WorkoutTracker.xcodeproj` from `project.yml` |
| `make build` | Build for the simulator |
| `make unit-test` | Run the Swift Testing unit suites (rotation, seed, sessions, progress) |
| `make ui-test` | Run the XCUITest end-to-end flows |
| `make test` | Run everything |
| `make screenshots` | Capture the main screens as PNGs in `build/screenshots/` |
| `make icons` | Redraw the light, dark and tinted app icons (`scripts/make-icon.swift`) |
| `make ipa VERSION=1.1` | Unsigned Release build packaged as `build/WorkoutTracker-1.1-unsigned.ipa` |
| `make testflight` | Signed Release build uploaded to TestFlight as Internal Only (see below) |
| `make clean` | Remove `build/` and the generated project |

Tests run on an iPhone 17 Pro simulator on the newest iOS you have installed. Pick another
simulator with `make test SIM="iPhone 17"` or a specific runtime with `OS=27.2`.
`DEST` overrides the whole destination, e.g. `make test DEST="$(scripts/ci-destination.sh)"`
picks an iPhone on the newest runtime you have installed.

## CI/CD

GitHub Actions (`.github/workflows/ci.yml`) runs on a `macos-26` runner with the latest stable Xcode:

| Trigger | What runs |
|---------|-----------|
| Push to `main`, pull request, manual run | Generate the project, then unit tests and UI tests on the newest iPhone simulator. On failure the `.xcresult` bundles are uploaded as an artifact. |
| Push a tag `v*` (e.g. `git tag v1.1 && git push origin v1.1`) | The tests, then `make ipa` with the tag as the version and the run number as the build, published as a GitHub Release. |

The release `.ipa` is **unsigned**. To get a build on your phone, use `make testflight` (below)
or install from Xcode. Uploading to TestFlight from CI would need App Store Connect API keys as
repository secrets, so for now it runs locally.

## TestFlight

`make testflight` archives a signed Release build and uploads it to App Store Connect as
**TestFlight Internal Only**, the same as Xcode's *Distribute App → TestFlight Internal Only*.

- Needs Xcode signed in (*Settings → Accounts*) to the paid team set as `DEVELOPMENT_TEAM` in
  `project.yml`, and the app already created in App Store Connect.
- Each upload needs a higher build number. It defaults to the current time (`202611251027`
  style). Set one yourself with `make testflight TESTFLIGHT_BUILD=...`. The version comes from
  `MARKETING_VERSION` in `project.yml`.
- `ITSAppUsesNonExemptEncryption = NO` is in the Info.plist, so builds don't stop at
  *Missing Compliance*.
- Export options are in `scripts/testflight-export.plist`. The build appears in TestFlight
  after 5–15 minutes of processing, and internal groups with automatic distribution get it then.

## Running on your iPhone

1. `make project && open WorkoutTracker.xcodeproj`
2. Signing uses the team in `DEVELOPMENT_TEAM` in `project.yml`. To use your own, change it
   there. (A free Apple ID works; apps signed that way expire after 7 days and need re-running.)
3. If `com.tzehon.WorkoutTracker` is taken, change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`.
4. Plug in the phone, select it as the run destination, press ⌘R.

## Data

- Stored locally with SwiftData (`default.store` in the app's Application Support). Nothing syncs.
- On first launch the Notion program and its Progression history are seeded once. A
  `UserDefaults` flag (`didSeedProgram.v1`) stops it from re-seeding if you later delete workouts.
- Installs from before Flexibility get Pancake replaced once on the next launch
  (`didReplacePancakeWithFlexibility.v1`): Pancake and the library exercises only it used are
  deleted (logged Pancake sessions stay in History), Flexibility 1/2 take its place, and your
  current week and what's done in it are kept. Every launch also links any exercise not yet in the
  exercise library.
- Deleting the app deletes all logged data.
- UI tests launch with `-UITestReset`, which uses a fresh in-memory store and doesn't touch real data.

## Imported history assumptions

The Notion Progression cells have no dates. The importer assumes:

- Each line in a cell is one session, **oldest first** (e.g. Bulgarian Pushup `8,8,6` then `6,6,3`).
- Session *k* of *n* is dated *(n − k)* weeks before first launch, so charts read left to right.
- `12s` / `35s` values are seconds.

## Guided training on iPhone

The app opens on **Train** for Rings & Running. This is the only active program. Existing workouts stay in **History**, including an **Unfinished** section for any manual sessions left open before the update. Earlier sessions do not advance the guided week.

Matching exercises automatically share past reps, seconds and notes. Tap a movement and expand **Previous sets and notes** to see earlier workouts. The timer shows the latest logged sets and most recent exercise note independently. Library notes stay visible separately. In review, **Use previous note** fills an empty note. Whole-workout notes remain with their workouts in History.

The standard schedule has three 30-minute home sessions and one 60-minute gym session. Select a weekday, choose a format and tap **Start workout**. Wednesday also offers a gym-only interval session and Sunday offers run/walk or incline walking.

On weekdays, **Site plan** starts directly with strength work. Prepare your shoulders and wrists before starting. Two accessory sets follow the upper-body work. Each set gets one minute followed by one minute of rest. This replaces the four-minute general warm-up and keeps all three leg rounds on Monday and Friday and all six cardio intervals on Wednesday.

| Day | Week A | Week B |
| --- | --- | --- |
| Monday | Ring triceps extension | Ring chest fly |
| Wednesday | Ring biceps curl | Ring face pull |
| Friday | Kneeling ring rollout | Single-leg calf raise |

Previous accessory selections now use the standard plan. Other day selections and saved timers are unchanged.

- Open a movement before starting to check its cue, tempo or ring setting. Strap marks are personal labels. Only an explicit cm value is a measured distance.
- During a workout, **Video & variations** pauses the clock. Choose a different movement for unlogged sets in this session or save the change for that movement in the guided plan. Close the guide and tap **Resume**.
- Use **Save & exit** to keep a single draft on the phone. **Finish** opens review. Check **Count as complete** for a finished session. Partial sessions still appear in History. Blank sets remain unlogged.
- The catalogue, schedule and log work offline. Opening a demonstration contacts YouTube. The website and iPhone use separate stores.

### Five-minute pancake finisher

On the standard Monday and Friday sessions, do adductor rock-backs for one minute per side. Spend 30 seconds hinging forward in a seated straddle, then 30 seconds lifting your heels with your legs together in Week A or apart in Week B. Alternate a 30-second pancake hold and 30 seconds sitting tall in a straddle twice.

### Pancake + Run

On Sunday, **Progressive pancake** starts with 20 minutes of pancake work, then a five-minute warm-up walk, a 30-minute conversational run and a five-minute cool-down. Run/walk replaces the steady run with six rounds of four minutes jogging and one minute walking. Incline walking replaces the run with a walk. **Classic format** places 10 minutes of pancake mobility before a five-minute walk and a 40-minute run.

Start gently. Roll the feet for one minute, then stretch the calves for one minute per position with toes forward, slightly out and slightly in. Switch sides halfway through each minute. Follow the timer for the remaining sets and recovery. Log actual reps and leave skipped sets blank.

| Guided weeks | Tailor’s Pose | Straddle J-Curl | Pancake Lifts |
|---|---|---|---|
| 1–2 | 3 × 6 | 3 × 4 | 2 × 5 |
| 3–4 | 3 × 8 | 3 × 5 | 2 × 6 |
| 5 onward | 4 × 8 | 4 × 5 | 3 × 6 |

The targets follow the guided week. Use a comfortable range, start J-Curls unloaded and take extra rest as needed. Record reach in centimetres at review to track changes.

### Optional device features

Use a development team with HealthKit access and automatic signing for both the app and the embedded TrainingTimer widget. The widget bundle ID must begin with the app bundle ID. Regenerate with `make project` after changing either ID.

Enable **Lock Screen timer** to request a Live Activity. While iOS suspends the app, the interval display can become stale and switch to a total countdown. Enable **Background interval alerts** for scheduled local notifications. Silent mode, Focus and device settings can suppress sounds. Keep the player visible for foreground cues.

Open a guided workout in History and tap **Save workout to Apple Health** to request permission to write a single workout. This exports the recorded timer duration starting at the session date. It does not infer calories, use a heart-rate sensor or read from Health. Changes to a saved local entry do not edit a previously exported Health workout.

Before shipping, check on a signed physical iPhone with both appearances, notifications allowed and denied, and Live Activities enabled and disabled. Verify pause, resume and early finish cancel outstanding cues. Check the exported workout in Health with a voluntary test session.

### Copy earlier site workouts

In the website, choose **Progress → Export** and save the JSON file to Files. In **Train → Training record → Import site history**, select that file. This is a one-time copy. Reimporting skips IDs already saved locally. Imported sessions contribute to charts and leave your training week unchanged. The export contains workout dates rather than precise start times. It does not include paused timers or all default preferences.

### Personal exercises and full backups

From Train, tap a movement or open **Video & variations** during a timer. **Choose from library** searches your entire library and can create a new entry. Choose **This session only** while training, or **Use in plan** to remember it for future workouts. Fixed preparation steps and rests stay fixed. A custom entry can have no linked video. The workout keeps its interval lengths and previously logged sets.

Use **More → Backup & Restore → Save backup to Files** for the full native archive. Save the unencrypted JSON somewhere private. The app retains no external copy. Keep an independent copy before changing phones or deleting the app.

**Choose backup** checks the file and previews the date, programme, library, session and set counts. Confirming replaces local records and settings, including unfinished workouts and the saved guided timer. The app keeps one protected local undo file under **Review pre-restore copy** until the next replacement. A restore never writes to Apple Health. Device permissions are separate. Website training-log.json files still go through Train and only add history.

Import limits protect the phone from oversized files. Native backups allow up to 24 MiB on disk, 16 MiB of decoded data and 100,000 model rows in total. Restored prescriptions allow up to 10 starting sets per exercise and 1,000 per workout. Website logs must be under 15,000,000 bytes with at most 2,500 sessions and 75,000 steps. Both formats also limit individual strings and collection sizes. Workouts checks the same native limits before exporting a backup.

Before release, update a device with an existing installation in place and compare its notes, logged sets and charts. The simulator migration test uses representative data written by the previous schema. The backup UI is available after installing this version.
