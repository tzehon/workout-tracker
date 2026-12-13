import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct GuidedPlanTests {
    let catalog = GuideCatalog.shared

    @Test func allDaysAndModesStayInBudget() throws {
        #expect(catalog.moves.count == 82)
        #expect(catalog.plans.count == 24)
        for move in catalog.moves {
            #expect(move.video.count == 11)
            #expect(move.swaps.allSatisfy { catalog.move($0) != nil })
        }
        for week in 1...8 {
            for day in 0...3 {
                for mode in ["standard", "classic", "hybrid", "balanced", "gym", "interval", "incline"] {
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

    @Test func timerAccountsForPausesAndSkippedTime() throws {
        let plan = try #require(catalog.plan(week: 1, day: 0, mode: "standard"))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var run = GuidedRun(plan: plan, day: 0, week: 1, preferences: GuidePreferences(), now: start)
        run.resume(at: start)
        run.pause(at: start.addingTimeInterval(90))
        #expect(run.index == 1)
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
        var run = GuidedRun(plan: plan, day: 2, week: 1, preferences: GuidePreferences())
        let first = try #require(run.strength.first)
        run.sets[first.id] = 8
        run.marks["ringpull"] = "0.75"
        run.reach = "31.5"
        run.change(base: "ringpull", to: "lring")
        #expect(run.strength.first?.move == "ringpull")
        #expect(run.strength.contains { $0.move == "lring" })
        let saved = try GuidedHistory.record(run, complete: true, in: db)
        #expect(saved.reachCM == 31.5)
        #expect(saved.sortedExercises.first?.loggedValues == [8])
        #expect(saved.sortedExercises.first?.ringSetting == "0.75")
        #expect(RotationEngine.events(sessions: [saved], resets: []).isEmpty)
        #expect(GuidedHistory.completed([saved], week: 1) == Set([2]))
        let duplicate = try GuidedHistory.record(run, complete: true, in: db)
        #expect(duplicate.id == saved.id)
        var logs = [saved]
        for day in [0, 1, 3] {
            let other = GuidedRun(plan: plan, day: day, week: 1, preferences: GuidePreferences())
            logs.append(try GuidedHistory.record(other, complete: day != 3, in: db))
        }
        #expect(GuidedHistory.currentWeek(logs) == 1)
        logs.last?.guidedComplete = true
        #expect(GuidedHistory.currentWeek(logs) == 2)
    }

    @Test func promotionRequiresMatchingSetup() throws {
        let move = try #require(catalog.move("ringpull"))
        let previous = PastPerformance(date: .now, values: [10,10,10], unit: .reps, ringSetting: "0.5")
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
        #expect(GuidedHistory.completed(logs, week: 1).isEmpty)
    }
}
