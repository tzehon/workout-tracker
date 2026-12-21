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
        try Self.checkPayload(payload)
        let file = Envelope(format: "com.tzehon.WorkoutTracker", version: 1, payload: payload,
                            checksum: Data(SHA256.hash(data: payload)))
        let data = try JSONEncoder().encode(file)
        guard data.count <= ImportLimits.backupBytes else { throw ImportLimits.Failure.tooLarge }
        return data
    }

    private static func checkPayload(_ payload: Data) throws {
        try ImportLimits.check(payload, bytes: ImportLimits.payloadBytes, stringBytes: 1_048_576,
                               containers: 100_008, separators: 1_000_000)
    }

    static func read(from url: URL) throws -> Self {
        try read(ImportLimits.read(url, limit: ImportLimits.backupBytes))
    }

    static func read(_ data: Data) throws -> Self {
        try ImportLimits.check(data, bytes: ImportLimits.backupBytes, stringBytes: ImportLimits.backupBytes,
                               containers: 1, separators: 3)
        guard let file = try? JSONDecoder().decode(Envelope.self, from: data),
              file.format == "com.tzehon.WorkoutTracker" else { throw Failure.invalid }
        guard file.version == 1 else { throw Failure.version }
        try checkPayload(file.payload)
        guard Data(SHA256.hash(data: file.payload)) == file.checksum,
              let backup = try? JSONDecoder().decode(Self.self, from: file.payload) else { throw Failure.invalid }
        try backup.validate()
        return backup
    }

    private func validate() throws {
        let rowCount = templates.count + slots.count + library.count + sessions.count
            + exercises.count + sets.count + resets.count
        guard rowCount <= 100_000 else { throw ImportLimits.Failure.tooLarge }
        let templateIDs = Set(templates.map(\.id))
        let sessionIDs = Set(sessions.map(\.id))
        let exerciseIDs = Set(exercises.map(\.id))
        // Leave room for increments and totals in the app's 64-bit Int calculations.
        // A valid checksum alone does not establish that these counts are safe.
        let counts = 0...Int(Int32.max)
        guard resets.allSatisfy({ counts.contains($0.weeksCompleted ?? 0) && RotationWeek(rawValue: $0.weekRaw) != nil }),
              templates.allSatisfy({ counts.contains($0.order) }),
              slots.allSatisfy({ counts.contains($0.order) }),
              exercises.allSatisfy({ counts.contains($0.order) }),
              sets.allSatisfy({ counts.contains($0.order) && counts.contains($0.value ?? 0) }),
              sessions.allSatisfy({ counts.contains($0.guidedDuration ?? 0) }) else { throw Failure.invalid }

        for session in sessions {
            switch (session.guidedWeek, session.guidedDay) {
            case (nil, nil) where !session.guidedComplete: break
            case let (week?, day?) where GuidedHistory.validWeeks.contains(week) && GuidedHistory.validDays.contains(day): break
            default: throw Failure.invalid
            }
        }

        // Soft links may legitimately reference removed templates. Validate the
        // actual SwiftData relationships and reject ambiguous object identities.
        guard templateIDs.count == templates.count, sessionIDs.count == sessions.count,
              exerciseIDs.count == exercises.count, Set(library.map(\.id)).count == library.count,
              Set(resets.map(\.id)).count == resets.count, Set(slots.map(\.id)).count == slots.count,
              Set(sets.map(\.id)).count == sets.count,
              exercises.compactMap(\.parent).allSatisfy({ sessionIDs.contains($0) }),
              sets.compactMap(\.parent).allSatisfy({ exerciseIDs.contains($0) }),
              library.allSatisfy({ (0...SessionFactory.maxSetsPerExercise).contains($0.plannedSets) }) else {
            throw Failure.invalid
        }
        // Count the rows starting a workout would allocate, including the minimum
        // one row for a zero-set prescription from an older archive.
        var startingSets: [UUID: Int] = [:]
        for slot in slots {
            guard (0...SessionFactory.maxSetsPerExercise).contains(slot.plannedSets) else { throw Failure.invalid }
            guard let parent = slot.parent else { continue }
            guard templateIDs.contains(parent) else { throw Failure.invalid }
            startingSets[parent, default: 0] += SessionFactory.startingSets(slot.plannedSets)
            guard startingSets[parent, default: 0] <= 1_000 else { throw ImportLimits.Failure.tooLarge }
        }
        if let preferences {
            try ImportLimits.check(preferences, bytes: 512_000, stringBytes: 65_536, containers: 16, separators: 10_000)
            guard (try? JSONDecoder().decode(GuidePreferences.self, from: preferences)) != nil else { throw Failure.invalid }
        }
        if let draft {
            try ImportLimits.check(draft, bytes: 512_000, stringBytes: 65_536, containers: 2_000, separators: 30_000)
            guard let run = try? JSONDecoder().decode(GuidedRun.self, from: draft),
                  GuidedHistory.validDays.contains(run.day), GuidedHistory.validWeeks.contains(run.week),
                  (1...120).contains(run.intervals.count),
                  (0...run.intervals.count).contains(run.index), (0...86400).contains(run.remaining),
                  (0...31536000).contains(run.elapsed),
                  run.sets.allSatisfy({ run.intervals.indices.contains($0.key) && counts.contains($0.value) }),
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

    // The original path is also the default for installations with an existing undo file.
    private static let alternateKey = "backup.alternateRecovery"

    static func currentRecovery(_ base: URL, defaults: UserDefaults = .standard) -> URL {
        let alternate = base.appendingPathExtension("alternate")
        let files = FileManager.default
        // If only one file exists, it wins even if the defaults write was interrupted.
        guard files.fileExists(atPath: alternate.path) else { return base }
        if !files.fileExists(atPath: base.path) { return alternate }
        return defaults.bool(forKey: alternateKey) ? alternate : base
    }

    func restore(context: ModelContext, recovery: URL, defaults: UserDefaults = .standard,
                 save: (ModelContext) throws -> Void = { try $0.save() }) throws {
        try validate()
        let previous = try Self(context: context, defaults: defaults)
        let data = try previous.encoded()
        _ = try Self.read(data)
        // Never overwrite the active undo file while it may be our only copy.
        let active = Self.currentRecovery(recovery, defaults: defaults)
        let useAlternate = active == recovery && FileManager.default.fileExists(atPath: active.path)
        let next = useAlternate ? recovery.appendingPathExtension("alternate") : recovery
        try data.write(to: next, options: [.atomic, .completeFileProtection])
        let db = ModelContext(context.container)
        db.autosaveEnabled = false
        do {
            try replace(in: db)
            try GuidedHistory.linkExistingExercises(in: db, save: false)
            try save(db)
        } catch {
            db.rollback()
            try? FileManager.default.removeItem(at: next)
            throw error
        }
        defaults.set(useAlternate, forKey: Self.alternateKey)
        if active != next { try? FileManager.default.removeItem(at: active) }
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
