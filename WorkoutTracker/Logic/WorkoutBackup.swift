import CryptoKit
import Foundation
import SwiftData

struct WorkoutBackup: Codable {
    let created: Date
    let templates: [WorkoutTemplateRow]
    let slots: [ExerciseTemplateRow]
    let library: [LibraryExerciseRow]
    let sessions: [WorkoutSessionRow]
    let exercises: [SessionExerciseRow]
    let sets: [SetEntryRow]
    let resets: [RotationResetRow]
    let appearance: String?
    let preferences: Data?
    let draft: Data?

    private struct Envelope: Codable {
        let format: String
        let version: Int
        let payload: Data
        let checksum: Data
    }

    enum Failure: LocalizedError {
        case invalid, version
        var errorDescription: String? {
            switch self {
            case .invalid: "This file is incomplete or damaged. Choose a full Workouts backup."
            case .version: "This backup needs a different version of Workouts."
            }
        }
    }

    init(context: ModelContext, defaults: UserDefaults = .standard) throws {
        if context.hasChanges { try context.save() }
        created = .now
        templates = try context.fetch(FetchDescriptor<WorkoutTemplate>()).map { WorkoutTemplateRow($0) }
        slots = try context.fetch(FetchDescriptor<ExerciseTemplate>()).map { ExerciseTemplateRow($0) }
        library = try context.fetch(FetchDescriptor<LibraryExercise>()).map { LibraryExerciseRow($0) }
        sessions = try context.fetch(FetchDescriptor<WorkoutSession>()).map { WorkoutSessionRow($0) }
        exercises = try context.fetch(FetchDescriptor<SessionExercise>()).map { SessionExerciseRow($0) }
        sets = try context.fetch(FetchDescriptor<SetEntry>()).map { SetEntryRow($0) }
        resets = try context.fetch(FetchDescriptor<RotationReset>()).map { RotationResetRow($0) }
        appearance = defaults.string(forKey: AppAppearance.storageKey)
        preferences = defaults.data(forKey: "guided.preferences")
        draft = defaults.data(forKey: "guided.session")
        try validate()
    }

    func encoded() throws -> Data {
        let payload = try JSONEncoder().encode(self)
        let file = Envelope(format: "com.tzehon.WorkoutTracker", version: 1, payload: payload,
                            checksum: Data(SHA256.hash(data: payload)))
        return try JSONEncoder().encode(file)
    }

    static func read(_ data: Data) throws -> Self {
        guard let file = try? JSONDecoder().decode(Envelope.self, from: data),
              file.format == "com.tzehon.WorkoutTracker" else { throw Failure.invalid }
        guard file.version == 1 else { throw Failure.version }
        guard Data(SHA256.hash(data: file.payload)) == file.checksum,
              let backup = try? JSONDecoder().decode(Self.self, from: file.payload) else { throw Failure.invalid }
        try backup.validate()
        return backup
    }

    private func validate() throws {
        let templateIDs = Set(templates.map(\.id))
        let sessionIDs = Set(sessions.map(\.id))
        let exerciseIDs = Set(exercises.map(\.id))
        // Soft links may legitimately reference removed templates. Validate the
        // actual SwiftData relationships and reject ambiguous object identities.
        guard templateIDs.count == templates.count, sessionIDs.count == sessions.count,
              exerciseIDs.count == exercises.count, Set(library.map(\.id)).count == library.count,
              Set(resets.map(\.id)).count == resets.count, Set(slots.map(\.id)).count == slots.count,
              Set(sets.map(\.id)).count == sets.count,
              slots.compactMap(\.parent).allSatisfy({ templateIDs.contains($0) }),
              exercises.compactMap(\.parent).allSatisfy({ sessionIDs.contains($0) }),
              sets.compactMap(\.parent).allSatisfy({ exerciseIDs.contains($0) }),
              slots.allSatisfy({ (0...10000).contains($0.plannedSets) }),
              library.allSatisfy({ (0...10000).contains($0.plannedSets) }) else { throw Failure.invalid }
        if let preferences {
            guard (try? JSONDecoder().decode(GuidePreferences.self, from: preferences)) != nil else { throw Failure.invalid }
        }
        if let draft {
            guard let run = try? JSONDecoder().decode(GuidedRun.self, from: draft),
                  (0...3).contains(run.day), run.week > 0, !run.intervals.isEmpty,
                  (0...run.intervals.count).contains(run.index), (0...86400).contains(run.remaining),
                  (0...31536000).contains(run.elapsed),
                  run.intervals.enumerated().allSatisfy({ pair in
                      pair.offset == pair.element.id && (1...86400).contains(pair.element.step.seconds)
                          && pair.element.round > 0 && pair.element.round <= pair.element.rounds
                          && (pair.element.move == "rest" || pair.element.resolved?.id == pair.element.move)
                  }) else { throw Failure.invalid }
        }
    }

    static var recoveryURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Workouts-Before-Restore.json")
    }

    // Save a protected undo point before starting the replacement. No database
    // deletion is committed unless every replacement row saves in one transaction.
    func restore(context: ModelContext, recovery: URL, defaults: UserDefaults = .standard) throws {
        try validate()
        let previous = try Self(context: context, defaults: defaults)
        let data = try previous.encoded()
        _ = try Self.read(data)
        try data.write(to: recovery, options: [.atomic, .completeFileProtection])
        let db = ModelContext(context.container)
        db.autosaveEnabled = false
        do {
            try replace(in: db)
            try db.save()
        } catch {
            db.rollback()
            throw error
        }
        defaults.set(true, forKey: Seeder.didSeedKey)
        defaults.set(true, forKey: Seeder.didReplacePancakeKey)
        defaults.set(appearance, forKey: AppAppearance.storageKey)
        defaults.set(preferences, forKey: "guided.preferences")
        defaults.set(draft, forKey: "guided.session")
    }

    private func replace(in db: ModelContext) throws {
        func remove<T: PersistentModel>(_ type: T.Type) throws {
            for row in try db.fetch(FetchDescriptor<T>()) { db.delete(row) }
        }
        try remove(SetEntry.self)
        try remove(SessionExercise.self)
        try remove(WorkoutSession.self)
        try remove(ExerciseTemplate.self)
        try remove(WorkoutTemplate.self)
        try remove(LibraryExercise.self)
        try remove(RotationReset.self)

        var workouts: [UUID: WorkoutTemplate] = [:]
        var logs: [UUID: WorkoutSession] = [:]
        var movements: [UUID: SessionExercise] = [:]
        for row in library { db.insert(row.make()) }
        for row in resets { db.insert(row.make()) }
        for row in templates {
            let model = row.make()
            db.insert(model)
            workouts[row.id] = model
        }
        for row in slots {
            let model = row.make()
            db.insert(model)
            if let parent = row.parent { model.workout = workouts[parent] }
        }
        for row in sessions {
            let model = row.make()
            db.insert(model)
            logs[row.id] = model
        }
        for row in exercises {
            let model = row.make()
            db.insert(model)
            if let parent = row.parent { model.session = logs[parent] }
            movements[row.id] = model
        }
        for row in sets {
            let model = row.make()
            db.insert(model)
            if let parent = row.parent { model.exercise = movements[parent] }
        }
    }
}
