import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct GuidedPlanTests {
    let catalog = GuideCatalog.shared

    @Test func allDaysAndModesStayInBudget() throws {
        #expect(catalog.moves.count == 87)
        #expect(catalog.plans.count == 24)
        for move in catalog.moves {
            if ["footRoll", "straddleCurl"].contains(move.id) {
                #expect(!move.cue.isEmpty)
            } else {
                #expect(move.video.count == 11)
            }
            #expect(move.swaps.allSatisfy { catalog.move($0) != nil })
        }
        for week in 1...8 {
            for day in 0...3 {
                for mode in ["standard", "classic", "hybrid", "gym", "interval", "incline"] {
                    let plan = try #require(catalog.plan(week: week, day: day, mode: mode))
                    #expect(plan.duration == (day == 3 ? 3600 : 1800))
                    for step in plan.timeline() {
                        #expect(step.step.seconds > 0)
                        #expect(step.move == "rest" || catalog.move(step.move) != nil)
                    }
                }
            }
        }
    }

    @Test func fridayAlternatesBarPullUpsAndRingChinUps() throws {
        for week in 1...8 {
            let plan = try #require(catalog.plan(week: week, day: 2, mode: "standard"))
            let expected = week.isMultiple(of: 2) ? "ringchin" : "pull"
            let block = try #require(plan.blocks.first)
            let pulls = plan.timeline().filter { $0.block == block.name && $0.move != "rest" }
            #expect(pulls.map(\.move) == Array(repeating: expected, count: 3))
            let move = try #require(pulls.first?.resolved)
            #expect(move.height.isEmpty == (expected == "pull"))
            let alternative = week.isMultiple(of: 2) ? "chin" : "ringpull"
            let swapped = plan.timeline(choices: [expected: alternative])
            #expect(swapped.filter { $0.move == alternative }.count == 3)
        }
    }

    @Test func weekdayAccessoriesKeepFullStrengthMobilityAndCardio() throws {
        let durations = [[720, 240, 540, 300], [540, 240, 180, 720, 120], [360, 360, 240, 540, 300]]
        for week in 1...8 {
            let moves = week.isMultiple(of: 2) ? ["fly", "facepull", "calf"] : ["tricep", "curl", "rollout"]
            for day in 0...2 {
                let plan = try #require(catalog.plan(week: week, day: day, mode: "standard"))
                #expect(plan.blocks.map(\.duration) == durations[day])
                #expect(!plan.blocks.contains { $0.name == "Warm-up" })
                let accessory = plan.timeline().filter { $0.block == "Accessory" }
                #expect(accessory.map(\.move) == [moves[day], "rest", moves[day], "rest"])
                #expect(accessory.allSatisfy { $0.step.seconds == 60 && $0.step.fixed == ($0.move == "rest") })
                let run = GuidedRun(plan: plan, day: day, week: week, preferences: GuidePreferences())
                #expect(run.strength.filter { $0.move == moves[day] }.count == 2)
                let beforeFinish = try #require(plan.blocks.dropLast().last)
                #expect(beforeFinish.rounds == (day == 1 ? 6 : 3))
            }
        }
    }

    @Test func legacyAccessoryPreferencesKeepOtherDayChoices() throws {
        let data = Data("""
        {"balanced":true,"modes":{"0":"balanced","1":"gym","3":"interval"},"choices":{"pull":"ringpull"},
         "marks":{"dip":"5"},"sound":false,"reminders":true,"live":false}
        """.utf8)
        let settings = try JSONDecoder().decode(GuidePreferences.self, from: data)
        #expect((0...3).map { settings.mode($0) } == ["standard", "gym", "standard", "interval"])
        #expect(settings.choices["pull"] == "ringpull")
        #expect(settings.marks["dip"] == "5")
        #expect(!settings.sound && settings.reminders)
    }

    @Test func pancakeFinishersAndSundayProgression() throws {
        for week in 1...9 {
            for day in [0, 2] {
                let plan = try #require(catalog.plan(week: week, day: day, mode: "standard"))
                let finish = try #require(plan.blocks.last)
                #expect(finish.name == "Pancake mobility")
                #expect(finish.duration == 300)
                #expect(finish.steps.map(\.base) == [
                    "rock", "rock", "hinge", week.isMultiple(of: 2) ? "straddle" : "compression",
                    "fold", "tall", "fold", "tall"
                ])
            }
            for mode in ["standard", "interval", "incline"] {
                let plan = try #require(catalog.plan(week: week, day: 3, mode: mode))
                #expect(plan.blocks.map(\.duration) == [240, 300, 480, 180, 300, 1800, 300])
                let cardio = mode == "incline" ? "inclinewalk" : "jog"
                #expect(plan.blocks.dropFirst(5).first?.steps.first?.base == cardio)
                #expect(plan.blocks.last?.name == "Cool-down")
                let run = GuidedRun(plan: plan, day: 3, week: week, preferences: GuidePreferences())
                #expect(run.reviewMoves.map(\.name) == [
                    "Rolling the feet", "Calf Stretch", "Tailor’s Pose", "Straddle J-Curl", "Pancake Lifts"
                ])
                let counts = run.reviewMoves.map { move in run.strength.filter { $0.move == move.id }.count }
                #expect(counts == (week < 5 ? [1, 3, 3, 3, 2] : [1, 3, 4, 4, 3]))
                let reps = run.reviewMoves.suffix(3).map(\.target)
                #expect(reps == (week <= 2 ? ["6", "4", "5"] : ["8", "5", "6"]))
                #expect(run.reviewMoves.suffix(3).map(\.tempo) == ["2310", "6240", "1013"])
                let angles = run.strength.filter { $0.move == "calfAngles" }
                #expect(Set(angles.map(\.step.note)).count == 3)
            }
        }
        let classic = try #require(catalog.plan(week: 1, day: 3, mode: "classic"))
        #expect(classic.blocks.map(\.duration) == [600, 300, 2400, 300])
    }

    @Test func sundayTimerAndDraftKeepTheirPrescription() throws {
        let plan = try #require(catalog.plan(week: 1, day: 3, mode: "standard"))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var run = GuidedRun(plan: plan, day: 3, week: 1, preferences: GuidePreferences(), now: start)
        run.resume(at: start)
        #expect(run.current?.move == "footRoll")
        run.catchUp(at: start.addingTimeInterval(240))
        let first = try #require(run.current)
        #expect(first.resolved?.prescription == "6 reps")
        run.sets[first.id] = 6
        run = try JSONDecoder().decode(GuidedRun.self, from: JSONEncoder().encode(run))
        #expect(run.current?.resolved?.prescription == "6 reps")
        #expect(run.sets[first.id] == 6)
        let swap = LibraryExercise(name: "Alternate")
        swap.targetText = "10"
        run.change(base: "tailorReps", to: GuideMove.snapshot(swap))
        #expect(run.current?.resolved?.target == "6")
        #expect(run.strength.last { $0.step.base == "tailorReps" }?.resolved?.target == "10")
        run.catchUp(at: start.addingTimeInterval(1200))
        #expect(run.current?.move == "walk")
        #expect(run.current?.block == "Warm-up")
        run.catchUp(at: start.addingTimeInterval(1500))
        #expect(run.current?.move == "jog")
        run.catchUp(at: start.addingTimeInterval(3300))
        #expect(run.current?.block == "Cool-down")
        run.catchUp(at: start.addingTimeInterval(3600))
        #expect(run.finished)
        #expect(run.elapsed == 3600)
    }

    @Test func timerAccountsForPausesAndSkippedTime() throws {
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences(), now: start)
        run.resume(at: start)
        run.pause(at: start.addingTimeInterval(90))
        #expect(run.index == 1)
        #expect(run.current?.move == "dip")
        #expect(run.remaining == 15)
        run.resume(at: start.addingTimeInterval(500))
        run.skip(1, at: start.addingTimeInterval(505))
        #expect(run.elapsed == 95)
        let data = try JSONEncoder().encode(run)
        run = try JSONDecoder().decode(GuidedRun.self, from: data)
        run.catchUp(at: start.addingTimeInterval(3000))
        #expect(run.finished)
        #expect(run.elapsed == 1790)
    }

    @Test func guidedHistoryPreservesRotationAndSets() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        try Seeder.seed(context: db)
        let plan = try #require(catalog.plan(week: 1, day: 2, mode: "standard"))
        var run = GuidedRun(plan: plan, day: 2, week: 1, preferences: GuidePreferences(choices: ["pull": "ringpull"]))
        let first = try #require(run.strength.first)
        run.sets[first.id] = 8
        run.marks["ringpull"] = "0.75"
        run.reach = "31.5"
        run.change(base: "pull", to: "lring")
        #expect(run.strength.first?.move == "ringpull")
        #expect(run.strength.contains { $0.move == "lring" })
        let saved = try GuidedHistory.record(run, complete: true, in: db)
        #expect(saved.reachCM == 31.5)
        #expect(saved.sortedExercises.first?.loggedValues == [8])
        #expect(saved.sortedExercises.first?.ringSetting == "0.75")
        #expect(RotationEngine.events(sessions: [saved], resets: []).isEmpty)
        #expect(GuidedHistory.Schedule([saved]).completed(week: 1) == Set([2]))
        let duplicate = try GuidedHistory.record(run, complete: true, in: db)
        #expect(duplicate.id == saved.id)
        var logs = [saved]
        for day in [0, 1, 3] {
            let other = GuidedRun(plan: plan, day: day, week: 1, preferences: GuidePreferences())
            logs.append(try GuidedHistory.record(other, complete: day != 3, in: db))
        }
        #expect(GuidedHistory.Schedule(logs).currentWeek == 1)
        logs.last?.guidedComplete = true
        #expect(GuidedHistory.Schedule(logs).currentWeek == 2)
    }

    @Test func useLastPreservesSkippedSetsAndCurrentEntries() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let move = try #require(catalog.move("pull"))
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences())
        let rows = run.strength.filter { $0.move == move.id }
        try #require(rows.count == 3)
        run.sets[rows[0].id] = 8
        run.sets[rows[2].id] = 6
        let log = try GuidedHistory.record(run, complete: true, in: db)
        let library = try db.fetch(FetchDescriptor<LibraryExercise>())
        let last = try #require(GuidedHistory.previous(move, sessions: [log], library: library).first)
        let expected: [Int?] = [8, nil, 6]
        #expect(last.setValues == expected)
        #expect(last.values == [8, 6])
        #expect(Format.values(last.setValues, unit: move.unit) == "8, –, 6")
        let manual = PerformanceLookup.last(exerciseTemplateID: nil, name: move.library, in: [log])
        #expect(manual?.setValues == expected)

        var next = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences())
        #expect(rows.map { next.previousValue(for: $0, from: last, library: library) } == expected)
        next.useLast(last, for: move, library: library)
        #expect(rows.map { next.sets[$0.id] } == expected)
        next.sets[rows[0].id] = 9
        next.useLast(last, for: move, library: library)
        #expect(next.sets[rows[0].id] == 9)
    }

    @Test func guidedLogKeepsPrescribedUnitAfterLibraryEdit() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let move = try #require(catalog.move("pull"))
        let first = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences())
        try GuidedHistory.record(first, complete: true, in: db)
        let library = try db.fetch(FetchDescriptor<LibraryExercise>())
        let entry = try #require(library.first { $0.guideKey == move.id })
        entry.unit = .seconds
        entry.perSide = true
        try db.save()

        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences(), library: library)
        let slot = try #require(run.strength.first { $0.move == move.id })
        run.sets[slot.id] = 8
        let log = try GuidedHistory.record(run, complete: true, in: db)
        let row = try #require(log.exercises.first { $0.libraryID == entry.id })
        #expect(row.unit == .reps)
        #expect(!row.perSide)
        #expect(entry.unit == .seconds)
        #expect(entry.perSide)
        let last = GuidedHistory.previous(move, sessions: [log], library: library)
        #expect(last.first?.values == [8])
    }

    @Test func changingPreferencesPreservesSessionRingMarks() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let plan = try #require(catalog.plan(week: 1, day: 2, mode: "standard"))
        let pull = try #require(catalog.move("ringpull"))
        let press = try #require(catalog.move("archerpush"))
        var preferences = GuidePreferences()
        preferences.choices["pull"] = pull.id
        preferences.marks = [pull.id: "1", "easyrow": "3", "incline": "4"]
        var run = GuidedRun(plan: plan, day: 2, week: 1, preferences: preferences)
        run.marks[pull.id] = "0.75"
        let last = PastPerformance(date: .now, setValues: [8], unit: press.unit, ringSetting: "6.5")
        run.useLast(last, for: press, library: [])

        run.applyMarkChanges(from: preferences.marks, to: [pull.id: "1", "easyrow": "5", "dip": "7"])
        #expect(run.marks["easyrow"] == "5")
        #expect(run.marks["dip"] == "7")
        #expect(run.marks["incline"] == nil)
        #expect(run.mark(pull) == "0.75")
        #expect(run.mark(press) == "6.5")

        let saved = try GuidedHistory.record(run, complete: true, in: container.mainContext)
        #expect(saved.exercises.first { $0.name == pull.library }?.ringSetting == "0.75")
        #expect(saved.exercises.first { $0.name == press.library }?.ringSetting == "6.5")
    }

    @Test func libraryAliasKeepsAllSetsInHistoryAndProgress() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let move = try #require(catalog.move("pull"))
        let seed = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences())
        try GuidedHistory.record(seed, complete: true, in: db)
        let library = try db.fetch(FetchDescriptor<LibraryExercise>())
        let entry = try #require(library.first { $0.guideKey == move.id })
        let alias = GuideMove.snapshot(entry)
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences())
        let rows = run.strength.filter { $0.move == move.id }
        try #require(rows.count == 3)
        run.sets[rows[0].id] = 7
        run.change(base: move.id, to: alias)
        run.sets[rows[2].id] = 9
        let log = try GuidedHistory.record(run, complete: true, in: db)
        let expected: [Int?] = [7, nil, 9]
        for choice in [move, alias] {
            let past = GuidedHistory.previous(choice, sessions: [log], library: library)
            #expect(past.first?.setValues == expected)
        }
        let manual = PerformanceLookup.last(exerciseTemplateID: nil, libraryID: entry.id, name: entry.name, in: [log])
        #expect(manual?.setValues == expected)
        let points = ProgressSeries.points(for: "lib:\(entry.id.uuidString)", in: [log])
        #expect(points.count == 1)
        #expect(points.first?.sets == [7, 9])
        #expect(points.first?.total == 16)
        #expect(points.first?.best == 9)
    }

    @Test func useLastCountsAliasesInWorkoutOrder() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let move = try #require(catalog.move("pull"))
        let entry = LibraryExercise(name: move.library, unit: move.unit, perSide: move.side)
        entry.guideKey = move.id
        db.insert(entry)
        let alias = GuideMove.snapshot(entry)
        let last = PastPerformance(date: .now, setValues: [8, 7, 6], unit: move.unit, ringSetting: "")
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences())
        let rows = run.strength.filter { $0.move == move.id }
        try #require(rows.count == 3)
        run.sets[rows[0].id] = 10
        run.change(base: move.id, to: alias)
        let second = run.intervals[rows[1].id]
        #expect(run.previousValue(for: second, from: last, library: [entry]) == 7)
        run.useLast(last, for: alias, library: [entry])
        let expected: [Int?] = [10, 7, 6]
        #expect(rows.map { run.sets[$0.id] } == expected)

        run.sets[rows[2].id] = nil
        run.change(base: move.id, to: move)
        run.useLast(last, for: move, library: [entry])
        #expect(rows.map { run.sets[$0.id] } == expected)
        let saved = try GuidedHistory.record(run, complete: true, in: db)
        let past = GuidedHistory.previous(move, sessions: [saved], library: [entry])
        #expect(past.first?.setValues == expected)
    }

    @Test func mixedRingSettingsKeepSetPositionsButPreventPromotion() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let plan = try #require(catalog.plan(week: 1, day: 2, mode: "standard"))
        let move = try #require(catalog.move("ringpull"))
        let entry = LibraryExercise(name: move.library, unit: move.unit, perSide: move.side)
        entry.guideKey = move.id
        db.insert(entry)
        let alias = GuideMove.snapshot(entry)
        var run = GuidedRun(plan: plan, day: 2, week: 1, preferences: GuidePreferences(choices: ["pull": "ringpull"]))
        let rows = run.strength.filter { $0.move == move.id }
        try #require(rows.count == 3)
        run.sets[rows[0].id] = 10
        run.change(base: "pull", to: alias)
        run.marks[move.id] = "0.5"
        run.marks[alias.id] = "1"
        run.sets[rows[1].id] = 11
        run.sets[rows[2].id] = 12
        let log = try GuidedHistory.record(run, complete: true, in: db)
        let last = try #require(GuidedHistory.previous(move, sessions: [log], library: [entry]).first)
        #expect(last.hasMixedRingSettings)
        #expect(last.values == [10, 11, 12])
        #expect(move.progression(after: [last, last], sets: 3, mark: "0.5") == nil)
        #expect(move.progression(after: [last, last], sets: 3, mark: "") == nil)
        var next = GuidedRun(plan: plan, day: 2, week: 1, preferences: GuidePreferences(choices: ["pull": "ringpull"]))
        next.marks[move.id] = "0.75"
        next.useLast(last, for: move, library: [entry])
        #expect(next.mark(move) == "0.75")
        #expect(rows.map { next.sets[$0.id] } == last.setValues)

        let swapped = try #require(log.exercises.first { $0.ringSetting == "1" && $0.libraryID == entry.id })
        swapped.ringSetting = "0.5"
        let same = try #require(GuidedHistory.previous(move, sessions: [log], library: [entry]).first)
        #expect(!same.hasMixedRingSettings)
        #expect(move.progression(after: [same, same], sets: 3, mark: "0.5") == "lring")
    }

    @Test func scheduleStopsAtFirstGapAndValidatesRestoredSlots() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        var sessions: [WorkoutSession] = []
        for week in (1...50).reversed() {
            for day in 0...3 {
                let log = WorkoutSession(templateID: nil, templateName: "Train", colorName: "teal", startedAt: .now)
                log.guidedWeek = week
                log.guidedDay = day
                log.guidedComplete = true
                log.finishedAt = .now
                sessions.append(log)
            }
        }
        #expect(GuidedHistory.Schedule(sessions).currentWeek == 51)
        let gap = try #require(sessions.first { $0.guidedWeek == 20 && $0.guidedDay == 2 })
        gap.isImported = true
        let schedule = GuidedHistory.Schedule(sessions + sessions)
        #expect(schedule.currentWeek == 20)
        #expect(schedule.completed(week: 20) == Set([0, 1, 3]))
        #expect(schedule.completed(week: 50).count == 4)

        db.insert(gap)
        for (week, day) in [(0, 1), (Int.max, 0), (2, -1), (1, 4)] {
            gap.guidedWeek = week
            gap.guidedDay = day
            #expect(throws: WorkoutBackup.Failure.self) { try WorkoutBackup(context: db) }
        }
        gap.guidedWeek = 2
        gap.guidedDay = nil
        #expect(throws: WorkoutBackup.Failure.self) { try WorkoutBackup(context: db) }
    }

    @Test func resumedLibraryEditsKeepIncompatibleSetsSeparate() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let entry = LibraryExercise(name: "Custom", unit: .seconds)
        db.insert(entry)
        var preferences = GuidePreferences()
        preferences.choices["pull"] = entry.id.uuidString
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: preferences, library: [entry])
        let rows = run.strength.filter { $0.step.base == "pull" }
        try #require(rows.count == 3)
        let timed = GuideMove.snapshot(entry)
        run.sets[rows[0].id] = 30
        let data = try JSONEncoder().encode(run)
        run = try JSONDecoder().decode(GuidedRun.self, from: data)
        entry.unit = .reps
        let reps = GuideMove.snapshot(entry)
        run.change(base: "pull", to: reps)
        run.sets[rows[1].id] = 7
        entry.perSide = true
        let unilateral = GuideMove.snapshot(entry)
        run.change(base: "pull", to: unilateral)
        run.sets[rows[2].id] = 5
        let moves = run.reviewMoves.filter { $0.sourceID == entry.id }
        #expect(moves == [timed, reps, unilateral])

        let saved = try GuidedHistory.record(run, complete: true, in: db)
        let snapshots = saved.sortedExercises.filter { $0.libraryID == entry.id }
        try #require(snapshots.count == 3)
        let series = ProgressSeries.series(in: [saved])
        #expect(Set(series.map(\.name)).count == 3)
        for (i, value) in [30, 7, 5].enumerated() {
            let row = snapshots[i]
            #expect(row.unit == moves[i].unit)
            #expect(row.perSide == moves[i].side)
            let previous = GuidedHistory.previous(moves[i], sessions: [saved], library: [entry])
            #expect(previous.first?.values == [value])
            let points = ProgressSeries.points(for: ProgressSeries.key(for: row), in: [saved])
            #expect(points.first?.sets == [value])
        }
    }

    @Test func promotionRequiresMatchingSetup() throws {
        let move = try #require(catalog.move("ringpull"))
        let previous = PastPerformance(date: .now, setValues: [10,10,10], unit: .reps, ringSetting: "0.5")
        #expect(move.progression(after: [previous, previous], sets: 3, mark: "0.5") == "lring")
        #expect(move.progression(after: [previous, previous], sets: 3, mark: "1") == nil)
        #expect(move.progression(after: [previous], sets: 3, mark: "0.5") == nil)
    }

    @Test func siteImportIsIdempotentAndSkipsBlankSets() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let data = Data("""
        [{"id":"log-ff6b59b1-41d2-4707-9756-f1fcbc8cac67","day":0,"week":1,"date":"2026-12-13",
          "minutes":"30","done":true,"gym":false,"workout":"Bullbar + Dips","reach":"18.5",
          "steps":[{"base":"pull","round":1,"rounds":3,"block":"Strength","sec":50},
                   {"base":"pull","round":2,"rounds":3,"block":"Strength","sec":50}],
          "sets":{"0":"7","1":""},"choices":{"0":"ringpull","1":"ringpull"},"heights":{"ringpull":"0.5"}}]
        """.utf8)
        let count = try SiteHistory.restore(data, in: container)
        let second = try SiteHistory.restore(data, in: container)
        #expect(count == 1)
        #expect(second == 0)
        let logs = try container.mainContext.fetch(FetchDescriptor<WorkoutSession>())
        #expect(logs.first?.sortedExercises.first?.loggedValues == [7])
        #expect(logs.first?.reachCM == 18.5)
        #expect(GuidedHistory.Schedule(logs).completed(week: 1).isEmpty)
    }
}
