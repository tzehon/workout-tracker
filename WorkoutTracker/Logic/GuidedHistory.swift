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
        return library.first { $0.guideKey == move.id } ?? library.first {
            $0.guideKey == nil && $0.name.caseInsensitiveCompare(move.library) == .orderedSame
                && $0.unit == move.unit && $0.perSide == move.side
        }
    }

    static func identity(of move: GuideMove, in library: [LibraryExercise]) -> String {
        (move.sourceID ?? linkedEntry(for: move, in: library)?.id)?.uuidString ?? move.id
    }

    static func previous(_ move: GuideMove, sessions: [WorkoutSession], library: [LibraryExercise]) -> [PastPerformance] {
        let id = move.sourceID ?? linkedEntry(for: move, in: library)?.id
        return sessions.filter(\.isFinished).sorted { $0.startedAt > $1.startedAt }.compactMap { log in
            PerformanceLookup.performance(in: log) { exercise in
                exercise.unit == move.unit && exercise.perSide == move.side &&
                (id != nil ? exercise.libraryID == id : exercise.name.caseInsensitiveCompare(move.library) == .orderedSame)
            }
        }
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
            if let index = latest[id], groups[index].first?.move == slot.move {
                groups[index].append(slot)
            } else {
                latest[id] = groups.count
                groups.append([slot])
            }
        }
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
        SessionFactory.finish(log, at: now)
        if save { try context.save() }
        return log
    }
}
