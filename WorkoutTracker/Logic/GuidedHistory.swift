import Foundation
import SwiftData

enum GuidedHistory {
    static let validWeeks = 1...Int(Int32.max)
    static let validDays = 0...3

    struct Schedule {
        let currentWeek: Int
        private let days: [Int: Set<Int>]

        init(_ sessions: [WorkoutSession]) {
            var completed: [Int: Set<Int>] = [:]
            for session in sessions where session.isFinished && !session.isImported && session.guidedComplete {
                guard let week = session.guidedWeek, validWeeks.contains(week),
                      let day = session.guidedDay, validDays.contains(day) else { continue }
                completed[week, default: []].insert(day)
            }
            var week = 1
            while completed[week]?.count == validDays.count { week += 1 }
            currentWeek = week
            days = completed
        }

        func completed(week: Int) -> Set<Int> { days[week] ?? [] }
    }

    static func linkedEntry(for move: GuideMove, in library: [LibraryExercise]) -> LibraryExercise? {
        if let source = move.sourceID { return library.first { $0.id == source } }
        if let linked = library.first(where: { $0.guideKey == move.id }) { return linked }
        // A catalog move can have a different display name from its original library name.
        // Prefer the original name, and never claim an ambiguous or already claimed entry.
        for name in [move.library, move.name] {
            let key = PerformanceLookup.key(for: name)
            let matches = library.filter {
                $0.guideKey == nil && $0.unit == move.unit && $0.perSide == move.side &&
                    PerformanceLookup.key(for: $0.name) == key
            }
            if !matches.isEmpty { return matches.count == 1 ? matches.first : nil }
        }
        return nil
    }

    // Upgrade in place so renaming an exercise before its first guided session keeps the link.
    // Repeat on launch for libraries restored from older backups. Never copy logs into the rotation.
    static func linkExistingExercises(in context: ModelContext, save: Bool = true) throws {
        let library = try context.fetch(FetchDescriptor<LibraryExercise>())
        for move in GuideCatalog.shared.moves where move.loggable {
            if let entry = linkedEntry(for: move, in: library), entry.guideKey == nil {
                entry.guideKey = move.id
            }
        }
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.templateName == "Pancake" }
        ))
        linkPancakeHistory(sessions, library: library)
        if save && context.hasChanges { try context.save() }
    }

    // The old Pancake migration deleted unused library entries. Once a guided entry exists,
    // repair only dangling soft links so Progress keeps one chart across the upgrade.
    private static func linkPancakeHistory(_ sessions: [WorkoutSession], library: [LibraryExercise]) {
        let liveIDs = Set(library.map(\.id))
        let moves = GuideCatalog.shared.moves.filter { $0.loggable && $0.group == "Mobility" }
        for session in sessions where session.templateName == "Pancake" && session.guidedWeek == nil {
            for row in session.exercises {
                if let id = row.libraryID, liveIDs.contains(id) { continue }
                guard let move = moves.first(where: {
                    $0.unit == row.unit && $0.side == row.perSide &&
                        PerformanceLookup.key(for: $0.library) == PerformanceLookup.key(for: row.name)
                }), let entry = linkedEntry(for: move, in: library) else { continue }
                row.libraryID = entry.id
            }
        }
    }

    static func identity(of move: GuideMove, in library: [LibraryExercise]) -> String {
        (move.sourceID ?? linkedEntry(for: move, in: library)?.id)?.uuidString ?? move.id
    }

    struct Record: Identifiable {
        let id: UUID
        let date: Date
        let performance: PastPerformance?
        let note: String
    }

    struct ExerciseHistory {
        let libraryNote: String
        let records: [Record]
        var performances: [PastPerformance] { records.compactMap(\.performance) }
        var lastNote: String? { records.first { !$0.note.isEmpty }?.note }
    }

    static func history(_ move: GuideMove, sessions: [WorkoutSession], library: [LibraryExercise]) -> ExerciseHistory {
        let entry = linkedEntry(for: move, in: library)
        let id = move.sourceID ?? entry?.id
        let names = [move.library, move.name].map { PerformanceLookup.key(for: $0) }
        let liveIDs = Set(library.map(\.id))
        func matches(_ row: SessionExercise) -> Bool {
            guard row.unit == move.unit, row.perSide == move.side else { return false }
            if let id, row.libraryID == id { return true }
            // The Pancake upgrade removed some library entries but retained their session snapshots.
            // Use names only for orphaned rows, never for an explicit custom choice or another live ID.
            guard move.sourceID == nil, row.libraryID.map({ !liveIDs.contains($0) }) ?? true else { return false }
            return names.contains(PerformanceLookup.key(for: row.name))
        }
        let records = sessions.filter(\.isFinished).sorted { $0.startedAt > $1.startedAt }.compactMap { log -> Record? in
            let rows = log.exercises.filter { matches($0) }
            guard !rows.isEmpty else { return nil }
            let result = PerformanceLookup.performance(in: log, rows: rows)
            let note = rows.sorted { $0.order < $1.order }.map { $0.note.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }.joined(separator: "\n")
            guard result != nil || !note.isEmpty else { return nil }
            return Record(id: log.id, date: log.startedAt, performance: result, note: note)
        }
        let libraryNote = entry.flatMap { $0.unit == move.unit && $0.perSide == move.side ? $0.notes : nil }
        return ExerciseHistory(libraryNote: libraryNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                               records: records)
    }

    static func previous(_ move: GuideMove, sessions: [WorkoutSession], library: [LibraryExercise]) -> [PastPerformance] {
        history(move, sessions: sessions, library: library).performances
    }

    static func number(_ text: String) -> Double? {
        guard let n = Double(text.replacingOccurrences(of: ",", with: ".")), n.isFinite, n >= 0 else { return nil }
        return n
    }

    @discardableResult
    static func record(_ run: GuidedRun, complete: Bool, in context: ModelContext, now: Date = .now, save: Bool = true) throws -> WorkoutSession {
        let existing = try context.fetch(FetchDescriptor<WorkoutSession>())
        if let saved = existing.first(where: { $0.id == run.id }) { return saved }
        let library = try context.fetch(FetchDescriptor<LibraryExercise>())
        let log = WorkoutSession(templateID: nil, templateName: run.title, colorName: run.gym ? "orange" : "teal",
                                 startedAt: run.started)
        log.id = run.id
        log.guidedWeek = run.week
        log.guidedDay = run.day
        log.guidedComplete = complete
        log.guidedDuration = Int(run.elapsed.rounded())
        log.kilometres = number(run.km)
        log.reachCM = number(run.reach)
        log.note = run.note
        context.insert(log)
        // Keep snapshots distinct but preserve A → alias → A ordering for the same exercise.
        var groups: [[GuideInterval]] = []
        var latest: [String: Int] = [:]
        for slot in run.strength {
            guard let move = slot.resolved else { continue }
            let id = identity(of: move, in: library)
            if let index = latest[id], groups[index].first?.resolved == move {
                groups[index].append(slot)
            } else {
                latest[id] = groups.count
                groups.append([slot])
            }
        }
        var created: [LibraryExercise] = []
        for (order, rows) in groups.enumerated() {
            guard let move = rows.first?.resolved else { continue }
            let key = move.id
            let linked = linkedEntry(for: move, in: library)
            let entry = linked ?? LibraryExercise(name: move.library, unit: move.unit, perSide: move.side)
            if linked == nil {
                if let source = move.sourceID { entry.id = source }
                entry.targetText = move.target
                entry.tempo = move.tempo
                entry.cue = move.cue
                entry.ringSetting = run.mark(move)
                context.insert(entry)
                created.append(entry)
            }
            if move.sourceID == nil { entry.guideKey = key }
            let item = SessionExercise(library: entry, order: order)
            // A linked library row can be edited independently of the guided prescription.
            if move.sourceID != nil { item.name = move.name }
            item.unitRaw = move.unit.rawValue
            item.perSide = move.side
            item.tempo = move.tempo
            item.targetText = move.target
            item.setsText = String(rows.count)
            item.ringSetting = run.mark(move)
            item.cue = move.cue
            item.note = run.notes[key] ?? ""
            item.restText = move.libraryRest ?? ""
            item.session = log
            log.exercises.append(item)
            for (i, slot) in rows.enumerated() {
                let set = SetEntry(order: i, value: run.sets[slot.id])
                set.exercise = item
                item.sets.append(set)
            }
        }
        if !created.isEmpty { linkPancakeHistory(existing, library: library + created) }
        SessionFactory.finish(log, at: now)
        if save { try context.save() }
        return log
    }
}
