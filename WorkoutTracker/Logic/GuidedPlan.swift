import Foundation

struct GuideMove: Codable, Identifiable, Hashable {
    let id, name, library, cue, video, group: String
    var target: String
    let tempo, setting, height: String
    let start: Int
    let seconds, side: Bool
    let ladder, swaps: [String]

    var sourceID: UUID?
    var libraryRest: String?
    var loggable: Bool { sourceID != nil || !target.isEmpty }

    // Copy the prescription for a draft. Library edits take effect on the next workout.
    static func snapshot(_ entry: LibraryExercise) -> GuideMove {
        let linked = entry.guideKey.flatMap { GuideCatalog.shared.move($0) }
        return GuideMove(id: entry.id.uuidString, name: entry.name, library: entry.name, cue: entry.cue,
                         video: linked?.video ?? "", group: "Library", target: entry.targetText,
                         tempo: entry.tempo, setting: entry.ringSetting,
                         height: linked?.height ?? (entry.ringSetting.isEmpty ? "" : "Personal strap mark"),
                         start: linked?.start ?? 0, seconds: entry.unit == .seconds, side: entry.perSide,
                         ladder: [], swaps: [], sourceID: entry.id, libraryRest: entry.restText)
    }

    var unit: MeasureUnit { seconds ? .seconds : .reps }
    var prescription: String {
        if sourceID != nil {
            if target.isEmpty { return unit.label + (side ? " per side" : "") }
            return Format.prescription(sets: "", target: target, unit: unit, perSide: side)
        }
        if target.isEmpty { return "Timed" }
        return target + (seconds ? " sec" : side ? " per side" : " reps")
    }

    var demo: URL {
        var parts = URLComponents(string: "https://www.youtube.com/watch")!
        parts.queryItems = [URLQueryItem(name: "v", value: video)]
        if start > 0 { parts.queryItems?.append(URLQueryItem(name: "t", value: "\(start)s")) }
        return parts.url!
    }

    func progression(after recent: [PastPerformance], sets: Int, mark: String) -> String? {
        guard sets > 0, let i = ladder.firstIndex(of: id), i + 1 < ladder.count,
              let high = Int(target.split(separator: "–").last ?? ""),
              recent.count >= 2, recent.prefix(2).allSatisfy({ result in
                  result.unit == unit && (height.isEmpty || (!result.hasMixedRingSettings && result.ringSetting == mark))
                      && result.values.count >= sets && result.values.allSatisfy { $0 >= high }
              }) else { return nil }
        return ladder[i+1]
    }
}

struct GuideStep: Codable {
    let base: String
    let seconds: Int
    let note: String
    let fixed: Bool
    let reps: Int?

    init(_ base: String, _ seconds: Int, note: String = "", fixed: Bool = false, reps: Int? = nil) {
        self.base = base
        self.seconds = seconds
        self.note = note
        self.fixed = fixed
        self.reps = reps
    }
}

struct GuideBlock: Codable {
    let name: String
    let rounds: Int
    let steps: [GuideStep]
    var duration: Int { rounds * steps.reduce(0) { $0 + $1.seconds } }
}

struct GuideInterval: Codable, Identifiable {
    let id: Int
    let block: String
    let round, rounds: Int
    let step: GuideStep
    var move: String
    var custom: GuideMove?
    var resolved: GuideMove? {
        if let custom { return custom }
        guard var result = GuideCatalog.shared.move(move) else { return nil }
        if move == step.base, let reps = step.reps { result.target = String(reps) }
        return result
    }
}

struct GuidePlan: Codable {
    let name: String
    let gym: Bool
    let blocks: [GuideBlock]
    var duration: Int { blocks.reduce(0) { $0 + $1.duration } }

    func timeline(choices: [String: String] = [:], library: [LibraryExercise] = []) -> [GuideInterval] {
        var items: [GuideInterval] = []
        for block in blocks {
            for round in 1...block.rounds {
                for step in block.steps {
                    let choice = choices[step.base] ?? step.base
                    let valid = GuideCatalog.shared.move(step.base)?.swaps.contains(choice) == true
                    let custom = !step.fixed && step.base != "rest"
                        ? library.first(where: { $0.id.uuidString == choice }).map { GuideMove.snapshot($0) } : nil
                    items.append(GuideInterval(id: items.count, block: block.name, round: round,
                                               rounds: block.rounds, step: step,
                                               move: custom?.id ?? (!step.fixed && valid ? choice : step.base), custom: custom))
                }
            }
        }
        return items
    }
}

struct GuideCatalog: Decodable {
    let moves: [GuideMove]
    let plans: [String: GuidePlan]

    static let shared: GuideCatalog = {
        guard let url = Bundle.main.url(forResource: "GuidedPlan", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(GuideCatalog.self, from: data) else {
            return GuideCatalog(moves: [], plans: [:])
        }
        return catalog
    }()
    static let days = ["Monday", "Wednesday", "Friday", "Sunday"]
    func move(_ id: String) -> GuideMove? { moves.first { $0.id == id } }

    // Alternate A/B as usual, but build Sunday's volume across both weeks.
    // Keep the final prescription after week eight. Each set includes recovery
    // and transition time so the whole flexibility session stays at 20 minutes.
    private func pancakeBlocks(week: Int) -> [GuideBlock] {
        let build = week >= 5
        let introductory = week <= 2
        func sets(_ name: String, _ move: String, rounds: Int, reps: Int,
                  work: Int, minutes: Int) -> GuideBlock {
            GuideBlock(name: name, rounds: rounds, steps: [
                GuideStep(move, work, reps: reps),
                GuideStep("rest", minutes * 60 / rounds - work, fixed: true)
            ])
        }
        return [
            GuideBlock(name: "Pancake prep", rounds: 1, steps: [
                GuideStep("footRoll", 60),
                GuideStep("calfAngles", 60, note: "Toes forward"),
                GuideStep("calfAngles", 60, note: "Toes turned slightly out"),
                GuideStep("calfAngles", 60, note: "Toes turned slightly in")
            ]),
            sets("Tailor’s Pose", "tailorReps", rounds: build ? 4 : 3,
                 reps: introductory ? 6 : 8, work: 50, minutes: 5),
            sets("Straddle J-Curl", "straddleCurl", rounds: build ? 4 : 3,
                 reps: introductory ? 4 : 5, work: 60, minutes: 8),
            sets("Pancake Lifts", "pancakeLifts", rounds: build ? 3 : 2,
                 reps: introductory ? 5 : 6, work: 30, minutes: 3)
        ]
    }

    func plan(week: Int, day: Int, mode: String) -> GuidePlan? {
        let a = !week.isMultiple(of: 2)
        let key = "\(a ? 1 : 2)-\(day)-"
        guard let main = plans[key + "standard"] else { return nil }
        let selected = plans[key + mode] ?? main
        // Classic already includes the shorter mobility block after its walking warm-up.
        if day == 3 && mode != "classic" {
            var blocks = selected.blocks
            guard !blocks.isEmpty else { return nil }
            blocks.insert(contentsOf: pancakeBlocks(week: week), at: 1)
            return GuidePlan(name: selected.name, gym: selected.gym, blocks: blocks)
        }
        guard mode == "balanced" else { return selected }
        var blocks = [GuideBlock(name: "Warm-up", rounds: 1, steps: [
            GuideStep("march", 60), GuideStep("circles", 30), GuideStep("squat", 30),
            GuideStep("easyrow", 30, fixed: true), GuideStep("incline", 30, fixed: true)
        ]), main.blocks[1]]
        if day == 2 { blocks.append(main.blocks[2]) }
        let accessory = (a ? ["tricep","curl","rollout"] : ["fly","facepull","calf"])[day]
        let extra = GuideBlock(name: "Accessory", rounds: 2,
                               steps: [GuideStep(accessory, 60), GuideStep("rest", 60, fixed: true)])
        if day == 1 {
            blocks += [extra, main.blocks[2],
                       GuideBlock(name: "Cardio intervals", rounds: 5, steps: [
                        GuideStep("fast", 30), GuideStep("climber", 30), GuideStep("march", 60)
                       ]), GuideBlock(name: "Cool-down", rounds: 1, steps: [GuideStep("march", 60)])]
        } else {
            let legs = main.blocks[main.blocks.count - 2]
            blocks += [extra, GuideBlock(name: "Single-leg strength", rounds: 2,
                                          steps: Array(legs.steps.prefix(2)) + [GuideStep("rest", 210 - legs.steps[0].seconds - legs.steps[1].seconds, fixed: true)]),
                       GuideBlock(name: "Pancake mobility", rounds: 1, steps: [
                        GuideStep("rock", 30, note: "Left leg out"), GuideStep("rock", 30, note: "Right leg out"),
                        GuideStep("hinge", 30), GuideStep(a ? "compression" : "straddle", 30),
                        GuideStep("fold", 45), GuideStep("tall", 15), GuideStep("fold", 45), GuideStep("tall", 15)
                       ])]
        }
        return GuidePlan(name: main.name, gym: false, blocks: blocks)
    }
}

struct GuidedRun: Codable, Identifiable {
    let id: UUID
    let week, day: Int
    let title: String
    let gym: Bool
    var intervals: [GuideInterval]
    var index = 0
    var elapsed: TimeInterval = 0
    var began: Date?
    var remaining: TimeInterval
    var started: Date
    var sets: [Int: Int] = [:]
    var marks: [String: String]
    var notes: [String: String] = [:]
    var note = ""
    var km = ""
    var reach = ""
    var finished: Bool { index >= intervals.count }
    var current: GuideInterval? { finished ? nil : intervals[index] }

    init(plan: GuidePlan, day: Int, week: Int, preferences: GuidePreferences, library: [LibraryExercise] = [], now: Date = .now, id: UUID = UUID()) {
        self.id = id
        self.day = day
        self.week = week
        title = plan.name
        gym = plan.gym
        intervals = plan.timeline(choices: preferences.choices, library: library)
        remaining = TimeInterval(intervals.first?.step.seconds ?? 0)
        started = now
        marks = preferences.marks
    }

    func timeLeft(_ now: Date) -> TimeInterval {
        max(0, remaining - max(0, now.timeIntervalSince(began ?? now)))
    }

    mutating func resume(at now: Date) {
        guard began == nil, !finished else { return }
        began = now
    }

    // Account for every elapsed interval, including time spent suspended.
    mutating func catchUp(at now: Date) {
        guard let start = began else { return }
        var delta = max(0, now.timeIntervalSince(start))
        while !finished && delta >= remaining {
            elapsed += remaining
            delta -= remaining
            index += 1
            remaining = TimeInterval(current?.step.seconds ?? 0)
        }
        if finished { began = nil; return }
        remaining -= delta
        elapsed += delta
        began = now
    }

    mutating func pause(at now: Date) {
        catchUp(at: now)
        began = nil
    }

    mutating func skip(_ direction: Int, at now: Date) {
        catchUp(at: now)
        index = max(0, min(intervals.count, index + direction))
        remaining = TimeInterval(current?.step.seconds ?? 0)
        if finished { began = nil }
    }

    mutating func change(base: String, to id: String) {
        guard let move = GuideCatalog.shared.move(id) else { return }
        change(base: base, to: move)
    }

    mutating func change(base: String, to move: GuideMove) {
        guard let original = GuideCatalog.shared.move(base),
              move.sourceID != nil || original.swaps.contains(move.id) || move.id == base else { return }
        for i in intervals.indices where i >= index && sets[i] == nil &&
            !intervals[i].step.fixed && intervals[i].step.base == base {
            intervals[i].move = move.id
            intervals[i].custom = move.sourceID == nil ? nil : move
        }
    }

    var strength: [GuideInterval] {
        intervals.filter { !$0.step.fixed && $0.resolved?.loggable == true }
    }
    // Use the same identity and measurement as history, even across mid-session swaps.
    private func occurrences(of move: GuideMove, library: [LibraryExercise]) -> [GuideInterval] {
        let identity = GuidedHistory.identity(of: move, in: library)
        return strength.filter { slot in
            guard let other = slot.resolved, other.unit == move.unit, other.side == move.side else { return false }
            return other.id == move.id || GuidedHistory.identity(of: other, in: library) == identity
        }
    }

    func previousValue(for item: GuideInterval, from last: PastPerformance, library: [LibraryExercise]) -> Int? {
        guard let move = item.resolved,
              let index = occurrences(of: move, library: library).firstIndex(where: { $0.id == item.id }),
              last.setValues.indices.contains(index) else { return nil }
        return last.setValues[index]
    }

    mutating func useLast(_ last: PastPerformance, for move: GuideMove, library: [LibraryExercise]) {
        let rows = occurrences(of: move, library: library)
        // Count aliases for positioning, but only fill the selected review section.
        for (row, value) in zip(rows, last.setValues) where row.resolved == move && sets[row.id] == nil {
            sets[row.id] = value
        }
        if !last.ringSetting.isEmpty { marks[move.id] = last.ringSetting }
    }

    // Review and Use last can override a mark just for this run.
    mutating func applyMarkChanges(from previous: [String: String], to updated: [String: String]) {
        for key in Set(previous.keys).union(updated.keys) where previous[key] != updated[key] {
            marks[key] = updated[key]
        }
    }

    // A resumed run may contain several prescriptions for the same library UUID.
    var reviewMoves: [GuideMove] {
        var seen = Set<GuideMove>()
        return strength.compactMap { $0.resolved }.filter { seen.insert($0).inserted }
    }
    func mark(_ move: GuideMove) -> String { marks[move.id] ?? move.setting }
}

struct GuidePreferences: Codable, Equatable {
    var choices: [String: String] = [:]
    var marks: [String: String] = [:]
    var modes: [Int: String] = [:]
    var sound = true
    var reminders = false
    var live = false
    var balanced = false
    func mode(_ day: Int) -> String { modes[day] ?? (balanced ? "balanced" : "standard") }
}
