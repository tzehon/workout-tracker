import Foundation
import SwiftData

/// Read the site's Progress > Export file without contacting the site or copying credentials.
enum SiteHistory {
    enum ImportError: LocalizedError {
        case invalid
        var errorDescription: String? { "Choose an unmodified Rings & Running training-log.json export." }
    }

    private struct Scalar: Decodable {
        let text: String
        init(from decoder: Decoder) throws {
            let input = try decoder.singleValueContainer()
            if let value = try? input.decode(String.self) { text = value }
            else if let value = try? input.decode(Int.self) { text = String(value) }
            else { text = String(try input.decode(Double.self)) }
        }
    }

    private struct Row: Decodable {
        let id, date: String
        let week, day: Int
        let minutes: Scalar
        let gym, done: Bool
        let workout, mode, notes: String?
        let steps: [Step]
        let sets: [String: Scalar]
        let choices, heights, exerciseNotes: [String: String]?
        let km, reach: Scalar?
    }
    private struct Step: Decodable {
        let base: String
        let sec: Int
        let fix: Bool?
        let block: String
        let round, rounds: Int
    }

    static func restore(_ data: Data, in container: ModelContainer) throws -> Int {
        guard data.count < 15_000_000, let rows = try? JSONDecoder().decode([Row].self, from: data) else {
            throw ImportError.invalid
        }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        var existing = Set(try db.fetch(FetchDescriptor<WorkoutSession>()).map(\.id))
        let catalog = GuideCatalog.shared
        var count = 0
        for row in rows {
            guard row.id.hasPrefix("log-"), let id = UUID(uuidString: String(row.id.dropFirst(4))),
                  (0...3).contains(row.day), (1...8).contains(row.week),
                  let start = formatter.date(from: row.date),
                  let minutes = GuidedHistory.number(row.minutes.text), minutes <= 999,
                  !row.steps.isEmpty, row.steps.count <= 120 else { throw ImportError.invalid }
            guard existing.insert(id).inserted else { continue }
            let plan = GuidePlan(name: row.workout ?? GuideCatalog.days[row.day], gym: row.gym && row.day == 1 || row.day == 3,
                                 blocks: [])
            var run = GuidedRun(plan: plan, day: row.day, week: row.week,
                                preferences: GuidePreferences(), now: start, id: id)
            run.elapsed = minutes * 60
            run.note = row.notes ?? ""
            run.km = row.km?.text ?? ""
            run.reach = row.reach?.text ?? ""
            run.marks = row.heights ?? [:]
            run.notes = row.exerciseNotes ?? [:]
            for (index, step) in row.steps.enumerated() {
                let key = String(index)
                let move = row.choices?[key] ?? step.base
                guard move == "rest" || catalog.move(move) != nil else { throw ImportError.invalid }
                let interval = GuideInterval(id: index, block: step.block, round: step.round, rounds: step.rounds,
                    step: GuideStep(step.base, step.sec, fixed: step.fix == true || step.block == "Warm-up"), move: move)
                run.intervals.append(interval)
                if let raw = row.sets[key]?.text, !raw.isEmpty {
                    guard let value = Int(raw), (0...999).contains(value) else { throw ImportError.invalid }
                    run.sets[index] = value
                }
            }
            let log = try GuidedHistory.record(run, complete: row.done, in: db,
                                               now: start.addingTimeInterval(run.elapsed), save: false)
            log.isImported = true
            count += 1
        }
        try db.save()
        return count
    }
}
