import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct GuidedHistoryTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let container: ModelContainer
    var db: ModelContext { container.mainContext }

    init() throws {
        container = try AppSchema.makeContainer(inMemory: true)
        try Seeder.seed(context: container.mainContext, now: now)
    }

    @Test func launchLinksExistingSetsAndNotesWithoutCreatingSessions() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: Seeder.didSeedKey)
        defaults.set(true, forKey: Seeder.didReplacePancakeKey)
        let entries = try db.fetch(FetchDescriptor<LibraryExercise>())
        let dip = try #require(entries.first { $0.name == "Ring Dip (Elbows in)" })
        dip.notes = "Straps at 6"
        let move = try #require(GuideCatalog.shared.move("dip"))
        let workouts = try db.fetch(FetchDescriptor<WorkoutTemplate>())
        let push = try #require(workouts.first { $0.name == "Push 1" })
        let session = SessionFactory.start(push, at: now, context: db)
        let row = try #require(session.exercises.first { $0.libraryID == dip.id })
        row.sortedSets[0].value = 9
        row.sortedSets[2].value = 7
        row.note = "Elbows in"
        SessionFactory.finish(session, at: now)
        let notesOnly = SessionFactory.start(push, at: now.addingTimeInterval(60), context: db)
        notesOnly.sortedExercises[0].note = "Slow descent"
        SessionFactory.finish(notesOnly, at: now.addingTimeInterval(90))
        let draft = SessionFactory.start(push, at: now.addingTimeInterval(120), context: db)
        draft.sortedExercises[0].note = "Unfinished"
        draft.sortedExercises[0].sortedSets[0].value = 99
        try db.save()
        let count = try db.fetchCount(FetchDescriptor<WorkoutSession>())
        try Seeder.prepare(context: db, defaults: defaults, now: now)
        #expect(dip.guideKey == move.id)
        dip.name = "My dips"
        try Seeder.prepare(context: db, defaults: defaults, now: now)
        let sessions = try db.fetch(FetchDescriptor<WorkoutSession>())
        #expect(sessions.count == count)
        let history = GuidedHistory.history(move, sessions: sessions, library: entries)
        #expect(history.libraryNote == "Straps at 6")
        #expect(history.records.map(\.note) == ["Slow descent", "Elbows in"])
        #expect(history.lastNote == "Slow descent")
        #expect(history.performances.count == 1)
        let last = try #require(history.performances.first)
        let expected: [Int?] = [9, nil, 7]
        #expect(Array(last.setValues.prefix(3)) == expected)
        #expect(row.name == "Ring Dip (Elbows in)")
        #expect(GuidedHistory.Schedule(sessions).completed(week: 1).isEmpty)
        let wall = try #require(GuideCatalog.shared.move("wallsit"))
        let imported = GuidedHistory.previous(wall, sessions: sessions, library: entries)
        #expect(imported.first?.values == [35, 35, 35])
    }

    @Test func matchingRespectsExplicitLinksAndMeasurement() throws {
        let move = try #require(GuideCatalog.shared.move("archerrow"))
        let alias = LibraryExercise(name: "  ARCHER RING ROW ", perSide: true)
        let wrongSide = LibraryExercise(name: move.library)
        let wrongUnit = LibraryExercise(name: move.library, unit: .seconds, perSide: true)
        let entries = [wrongSide, wrongUnit, alias]
        #expect(GuidedHistory.linkedEntry(for: move, in: entries)?.id == alias.id)
        let other = LibraryExercise(name: alias.name, perSide: true)
        #expect(GuidedHistory.linkedEntry(for: move, in: entries + [other]) == nil)
        let session = WorkoutSession(templateID: nil, templateName: "Rows", colorName: "blue", startedAt: now)
        db.insert(session)
        for entry in entries + [other] {
            db.insert(entry)
            let row = SessionFactory.addExercise(entry, to: session)
            row.note = "Ignore"
            row.sortedSets[0].value = 10
        }
        other.guideKey = move.id
        session.sortedExercises.last?.note = "Correct"
        SessionFactory.finish(session, at: now)
        let history = GuidedHistory.history(move, sessions: [session], library: entries + [other])
        #expect(history.lastNote == "Correct")
        #expect(history.performances.first?.values == [10])
        let custom = GuideMove.snapshot(alias)
        let separate = GuidedHistory.history(custom, sessions: [session], library: entries + [other])
        #expect(separate.lastNote == "Ignore")
    }
}
