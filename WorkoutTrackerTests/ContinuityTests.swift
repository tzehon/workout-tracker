import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct ContinuityTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func writeOriginalStore(_ url: URL) throws -> UUID {
        let container = try OriginalStore.open(url)
        let db = container.mainContext
        let entry = OriginalStore.LibraryExercise(name: "Slow row")
        entry.notes = "Keep the top hold"
        entry.ringSetting = "0.75"
        db.insert(entry)
        let workout = OriginalStore.WorkoutTemplate(name: "Rows", order: 0, colorName: "teal", inWeekA: true, inWeekB: false)
        workout.weekAPosition = 2
        db.insert(workout)
        let slot = OriginalStore.ExerciseTemplate(name: entry.name, order: 0, setsText: "3",
                                                  plannedSets: 3, targetText: "6-8", restText: "90s")
        db.insert(slot)
        slot.workout = workout
        slot.libraryID = entry.id
        let session = OriginalStore.WorkoutSession(templateID: workout.id, templateName: workout.name,
                                                   colorName: "teal", startedAt: date)
        db.insert(session)
        session.note = "After travel"
        session.finishedAt = date.addingTimeInterval(1800)
        let row = OriginalStore.SessionExercise()
        db.insert(row)
        row.exerciseTemplateID = slot.id
        row.libraryID = entry.id
        row.name = entry.name
        row.session = session
        row.note = "Full range"
        row.ringSetting = entry.ringSetting
        let values: [Int?] = [8, nil, 6]
        for (i, value) in values.enumerated() {
            let set = OriginalStore.SetEntry(order: i, value: value)
            db.insert(set)
            set.exercise = row
        }
        db.insert(OriginalStore.RotationReset(date: date.addingTimeInterval(-60), week: .a, weeksCompleted: 4))
        try db.save()
        return entry.id
    }

    @Test func upgradeFromPreviousReleasePreservesPersonalHistory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("original.store")
        let originalID = try autoreleasepool { try writeOriginalStore(url) }
        let schema = Schema(AppSchema.models)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
        let db = container.mainContext
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: Seeder.didSeedKey)
        defaults.set(true, forKey: Seeder.didReplacePancakeKey)
        try Seeder.prepare(context: db, defaults: defaults, now: date)
        let entries = try db.fetch(FetchDescriptor<LibraryExercise>())
        let workouts = try db.fetch(FetchDescriptor<WorkoutTemplate>())
        let sessions = try db.fetch(FetchDescriptor<WorkoutSession>())
        let resets = try db.fetch(FetchDescriptor<RotationReset>())
        #expect(entries.count == 1)
        #expect(entries.first?.id == originalID)
        #expect(entries.first?.guideKey == nil)
        #expect(entries.first?.notes == "Keep the top hold")
        #expect(workouts.first?.weekAPosition == 2)
        let slot = try #require(workouts.first?.exercises.first)
        #expect(slot.libraryID == originalID)
        #expect(resets.first?.weeksCompleted == 4)
        #expect(sessions.count == 1)
        let log = try #require(sessions.first)
        #expect(log.note == "After travel")
        #expect(log.guidedWeek == nil)
        #expect(!log.guidedComplete)
        #expect(!log.healthSaved)
        let row = try #require(log.exercises.first)
        #expect(row.exerciseTemplateID == slot.id)
        #expect(row.libraryID == originalID)
        #expect(row.ringSetting == "0.75")
        #expect(row.note == "Full range")
        #expect(row.sortedSets.count == 3)
        #expect(row.sortedSets[1].value == nil)
        let chart = ProgressSeries.points(for: ProgressSeries.key(for: row), in: sessions)
        #expect(chart.first?.total == 14)
        #expect(chart.first?.best == 8)
    }

    @Test func backupBoundsStartingSetsPerWorkout() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let first = WorkoutTemplate(name: "First", order: 0, colorName: "blue", inWeekA: true, inWeekB: false)
        let second = WorkoutTemplate(name: "Second", order: 1, colorName: "blue", inWeekA: false, inWeekB: true)
        db.insert(first)
        db.insert(second)
        let entry = LibraryExercise(name: "Row")
        db.insert(entry)
        entry.plannedSets = 10
        for _ in 0..<100 { ExerciseLibrary.add(entry, to: first) }
        let extra = ExerciseLibrary.add(entry, to: second)
        try db.save()
        _ = try WorkoutBackup(context: db)
        extra.plannedSets = 11
        #expect(throws: WorkoutBackup.Failure.self) { try WorkoutBackup(context: db) }
        extra.plannedSets = 0
        extra.workout = first
        #expect(throws: ImportLimits.Failure.self) { try WorkoutBackup(context: db) }
        extra.workout = second
        entry.plannedSets = Int.max
        #expect(throws: WorkoutBackup.Failure.self) { try WorkoutBackup(context: db) }
        #expect(SessionFactory.startingSets(entry.plannedSets) == 10)
    }

    @Test func fileReadStopsAtLimitAndAcceptsExactSize() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = Data(repeating: 65, count: 65_537)
        try bytes.write(to: url)
        let result = try ImportLimits.read(url, limit: bytes.count)
        #expect(result == bytes)
        #expect(throws: ImportLimits.Failure.self) { try ImportLimits.read(url, limit: bytes.count - 1) }
    }

    @Test func importBoundsApplyBeforeDecoding() throws {
        func check(_ json: String) throws {
            try ImportLimits.check(Data(json.utf8), bytes: 64, stringBytes: 12, containers: 2, separators: 1)
        }
        try check(#"["a\",[{,,",{}]"#)
        #expect(throws: ImportLimits.Failure.self) { try check("[[],[]]") }
        #expect(throws: ImportLimits.Failure.self) { try check("[1,2,3]") }
        #expect(throws: ImportLimits.Failure.self) { try check(#"["1234567890123"]"#) }
        let container = try AppSchema.makeContainer(inMemory: true)
        let oversized = Data(repeating: 65, count: 65_537)
        let input = Data("[\"".utf8) + oversized + Data("\"]".utf8)
        #expect(throws: ImportLimits.Failure.self) { try SiteHistory.restore(input, in: container) }
        let rows = try container.mainContext.fetch(FetchDescriptor<WorkoutSession>())
        #expect(rows.isEmpty)
    }

    @Test func backupRejectsInvalidRotationCountsBeforeReplacement() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let reset = RotationReset(date: date, week: .a, weeksCompleted: 5)
        db.insert(reset)
        let backup = try WorkoutBackup(context: db)
        let source = try JSONEncoder().encode(backup)
        let object = try JSONSerialization.jsonObject(with: source)
        var fields = try #require(object as? [String: Any])
        var rows = try #require(fields["resets"] as? [[String: Any]])
        try #require(rows.count == 1)
        for count in [-1, Int.max] {
            rows[0]["weeksCompleted"] = count
            fields["resets"] = rows
            let data = try JSONSerialization.data(withJSONObject: fields)
            let invalid = try JSONDecoder().decode(WorkoutBackup.self, from: data)
            // Exercise validation after the checksum has passed.
            let file = try invalid.encoded()
            #expect(throws: WorkoutBackup.Failure.self) { try WorkoutBackup.read(file) }
            #expect(reset.weeksCompleted == 5)
        }
    }

    @Test func legacyCounterAtMaximumStillAdvancesWeek() {
        let id = UUID()
        let engine = RotationEngine(weekA: [id], weekB: [UUID()])
        let state = engine.state(for: [
            RotationEvent(date: date, kind: .reset(to: .a, weeksCompleted: Int.max)),
            RotationEvent(date: date.addingTimeInterval(1), kind: .completed(templateID: id))
        ])
        #expect(state.week == .b)
        #expect(state.weeksCompleted == Int.max)
    }

    @Test func fullBackupRestoresEditsBlankSetsAndUndo() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let undo = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: undo)
            try? FileManager.default.removeItem(at: undo.appendingPathExtension("alternate"))
        }
        try Seeder.prepare(context: db, defaults: defaults, now: date)
        let entry = try ExerciseLibrary.create(named: "Custom hold", context: db)
        entry.notes = "Check shoulder"
        entry.ringSetting = "7"
        let id = entry.id
        let workout = try #require(try db.fetch(FetchDescriptor<WorkoutTemplate>()).first)
        let slot = ExerciseLibrary.add(entry, to: workout)
        let slotID = slot.id
        let session = SessionFactory.start(workout, at: date, context: db)
        session.note = "Unfinished"
        let row = try #require(session.sortedExercises.last)
        row.note = "Left first"
        row.sortedSets.first?.value = 21
        db.insert(RotationReset(date: date, week: .b, weeksCompleted: 5))
        var prefs = GuidePreferences()
        prefs.choices["pull"] = id.uuidString
        let plan = try #require(GuideCatalog.shared.plan(week: 1, day: 0, mode: "standard"))
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: prefs, library: [entry], now: date)
        run.reach = "28.5"
        let finished = try GuidedHistory.record(run, complete: true, in: db, now: date)
        finished.healthSaved = true
        let draft = GuidedRun(plan: plan, day: 0, week: 1, preferences: prefs, library: [entry], now: date)
        defaults.set(try JSONEncoder().encode(draft), forKey: "guided.session")
        defaults.set(try JSONEncoder().encode(prefs), forKey: "guided.preferences")
        defaults.set("dark", forKey: AppAppearance.storageKey)
        let backup = try WorkoutBackup(context: db, defaults: defaults)
        let data = try backup.encoded()
        let decoded = try WorkoutBackup.read(data)
        #expect(throws: WorkoutBackup.Failure.self) { try WorkoutBackup.read(Data(data.dropLast(10))) }
        entry.notes = "Later revision"
        defaults.removeObject(forKey: "guided.session")
        defaults.set("light", forKey: AppAppearance.storageKey)
        try db.save()
        let badURL = undo.appendingPathComponent("missing/file.json")
        do {
            try decoded.restore(context: db, recovery: badURL, defaults: defaults)
            Issue.record("Restore must stop when the undo copy cannot be written")
        } catch {
            #expect(entry.notes == "Later revision")
        }
        try decoded.restore(context: db, recovery: undo, defaults: defaults)
        let restored = ModelContext(container)
        let check = try WorkoutBackup(context: restored, defaults: defaults)
        #expect(check.library.count == backup.library.count)
        #expect(check.templates.count == backup.templates.count)
        #expect(check.slots.count == backup.slots.count)
        #expect(check.exercises.count == backup.exercises.count)
        #expect(check.sets.count == backup.sets.count)
        #expect(check.resets.first?.weeksCompleted == 5)
        #expect(check.draft == backup.draft)
        #expect(check.preferences == backup.preferences)
        #expect(check.appearance == "dark")
        #expect(check.library.first(where: { $0.id == id })?.notes == "Check shoulder")
        let logs = try restored.fetch(FetchDescriptor<WorkoutSession>())
        #expect(logs.count == backup.sessions.count)
        #expect(logs.contains { $0.reachCM == 28.5 && $0.healthSaved && $0.guidedComplete })
        #expect(logs.contains { $0.isImported })
        let unfinished = try #require(logs.first { !$0.isFinished && $0.note == "Unfinished" })
        let item = try #require(unfinished.sortedExercises.last)
        #expect(item.exerciseTemplateID == slotID)
        #expect(item.libraryID == id)
        #expect(item.note == "Left first")
        #expect(item.loggedValues == [21])
        #expect(item.sortedSets.last?.value == nil)
        let undoData = try Data(contentsOf: WorkoutBackup.currentRecovery(undo, defaults: defaults))
        let previous = try WorkoutBackup.read(from: WorkoutBackup.currentRecovery(undo, defaults: defaults))
        #expect(previous.library.first(where: { $0.id == id })?.notes == "Later revision")
        // Simulate a save failure after replacement rows have been staged.
        do {
            try previous.restore(context: restored, recovery: undo, defaults: defaults) { writer in
                #expect(writer.hasChanges)
                throw CocoaError(.fileWriteOutOfSpace)
            }
            Issue.record("A failed database save must abort the undo")
        } catch let error as CocoaError {
            #expect(error.code == .fileWriteOutOfSpace)
        }
        let retained = try Data(contentsOf: WorkoutBackup.currentRecovery(undo, defaults: defaults))
        #expect(retained == undoData)
        let unchanged = try WorkoutBackup(context: ModelContext(container), defaults: defaults)
        #expect(unchanged.appearance == "dark")
        #expect(unchanged.library.first(where: { $0.id == id })?.notes == "Check shoulder")
        try WorkoutBackup.read(retained).restore(context: restored, recovery: undo, defaults: defaults)
        let redo = try WorkoutBackup.read(Data(contentsOf: WorkoutBackup.currentRecovery(undo, defaults: defaults)))
        #expect(redo.appearance == "dark")
        #expect(redo.library.first(where: { $0.id == id })?.notes == "Check shoulder")
        let undone = try WorkoutBackup(context: ModelContext(container), defaults: defaults)
        #expect(undone.appearance == "light")
        #expect(undone.draft == nil)
        #expect(undone.library.first(where: { $0.id == id })?.notes == "Later revision")
    }

    @Test func librarySwapsKeepFinishedSetsAndUseStableProgressKey() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let db = container.mainContext
        let entry = LibraryExercise(name: "My hang", unit: .seconds, perSide: true)
        db.insert(entry)
        entry.ringSetting = "2.5"
        entry.cue = "Controlled"
        entry.notes = "Library note"
        entry.targetText = ""
        let plan = try #require(GuideCatalog.shared.plan(week: 1, day: 0, mode: "standard"))
        var prefs = GuidePreferences()
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: prefs, now: date)
        let first = try #require(run.strength.first)
        run.sets[first.id] = 7
        let custom = GuideMove.snapshot(entry)
        run.change(base: first.step.base, to: custom)
        #expect(run.strength.first?.move == first.move)
        #expect(run.strength.filter { $0.move == custom.id }.count == 2)
        let next = try #require(run.strength.first { $0.move == custom.id })
        run.sets[next.id] = 25
        run.notes[custom.id] = "Good hold"
        let data = try JSONEncoder().encode(run)
        run = try JSONDecoder().decode(GuidedRun.self, from: data)
        entry.name = "My renamed hang"
        let saved = try GuidedHistory.record(run, complete: true, in: db, now: date)
        let item = try #require(saved.exercises.first { $0.libraryID == entry.id })
        #expect(item.name == "My hang")
        #expect(item.note == "Good hold")
        #expect(item.unit == .seconds)
        #expect(item.perSide)
        #expect(item.ringSetting == "2.5")
        #expect(item.loggedValues == [25])
        #expect(entry.guideKey == nil)
        #expect(entry.notes == "Library note")
        #expect(saved.sortedExercises.first?.loggedValues == [7])
        let last = GuidedHistory.previous(GuideMove.snapshot(entry), sessions: [saved], library: [entry])
        #expect(last.first?.values == [25])
        #expect(prefs.choices.isEmpty)
        prefs.choices[first.step.base] = custom.id
        let later = GuidedRun(plan: plan, day: 0, week: 1, preferences: prefs, library: [entry], now: date)
        #expect(later.strength.first?.resolved?.name == entry.name)
        #expect(later.intervals.map { $0.step.seconds } == run.intervals.map { $0.step.seconds })
        #expect(plan.timeline(choices: prefs.choices)[first.id].move == first.move)
    }
}
