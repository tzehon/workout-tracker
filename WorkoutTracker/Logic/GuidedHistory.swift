import Foundation
import SwiftData

enum GuidedHistory {
    static func completed(_ sessions: [WorkoutSession], week: Int) -> Set<Int> {
        Set(sessions.filter { $0.isFinished && !$0.isImported && $0.guidedComplete && $0.guidedWeek == week }
            .compactMap(\.guidedDay))
    }

    static func currentWeek(_ sessions: [WorkoutSession]) -> Int {
        var week = 1
        while completed(sessions, week: week).count == 4 { week += 1 }
        return week
    }

    static func previous(_ move: GuideMove, sessions: [WorkoutSession], library: [LibraryExercise]) -> [PastPerformance] {
        let id = move.sourceID ?? library.first { $0.guideKey == move.id }?.id
        return sessions.filter(\.isFinished).sorted { $0.startedAt > $1.startedAt }.compactMap { log in
            guard let row = log.exercises.first(where: { exercise in
                exercise.unit == move.unit && exercise.perSide == move.side && !exercise.loggedValues.isEmpty &&
                (id != nil ? exercise.libraryID == id : exercise.name.caseInsensitiveCompare(move.library) == .orderedSame)
            }) else { return nil }
            return PastPerformance(date: log.startedAt, setValues: row.sortedSets.map(\.value), unit: row.unit, ringSetting: row.ringSetting)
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
        for (order, key) in run.loggedIDs.enumerated() {
            guard let move = run.strength.first(where: { $0.move == key })?.resolved else { continue }
            let rows = run.strength.filter { $0.move == key }
            let linked: LibraryExercise?
            if let source = move.sourceID {
                linked = library.first { $0.id == source }
            } else {
                linked = library.first { $0.guideKey == key } ?? library.first {
                    $0.guideKey == nil && $0.name.caseInsensitiveCompare(move.library) == .orderedSame
                        && $0.unit == move.unit && $0.perSide == move.side
                }
            }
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
