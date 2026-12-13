import Foundation
import SwiftData
@testable import WorkoutTracker

// Frozen storage layout from main at 91cc88f. No guide fields or dependencies
// on the app's current model classes. SwiftData uses unqualified entity names.
enum OriginalStore {
    @Model
    final class WorkoutTemplate {
        var id: UUID = UUID()
        var name: String = ""
        var order: Int = 0
        var colorName: String = "blue"
        var inWeekA: Bool = false
        var inWeekB: Bool = false
        var weekAPosition: Int?
        var weekBPosition: Int?
        @Relationship(deleteRule: .cascade, inverse: \ExerciseTemplate.workout)
        var exercises: [ExerciseTemplate] = []

        init(name: String, order: Int, colorName: String, inWeekA: Bool, inWeekB: Bool) {
            self.id = UUID()
            self.name = name
            self.order = order
            self.colorName = colorName
            self.inWeekA = inWeekA
            self.inWeekB = inWeekB
        }
    }

    @Model
    final class ExerciseTemplate {
        var id: UUID = UUID()
        var name: String = ""
        var order: Int = 0
        var groupLabel: String = ""
        var setsText: String = ""
        var plannedSets: Int = 3
        var targetText: String = ""
        var unitRaw: String = MeasureUnit.reps.rawValue
        var perSide: Bool = false
        var restText: String = ""
        var ringSetting: String = ""
        var tempo: String = ""
        var cue: String = ""
        var libraryID: UUID?
        var workout: WorkoutTemplate?

        init(
            name: String,
            order: Int,
            groupLabel: String = "",
            setsText: String,
            plannedSets: Int,
            targetText: String,
            unit: MeasureUnit = .reps,
            perSide: Bool = false,
            restText: String,
            ringSetting: String = "",
            tempo: String = "",
            cue: String = ""
        ) {
            self.id = UUID()
            self.name = name
            self.order = order
            self.groupLabel = groupLabel
            self.setsText = setsText
            self.plannedSets = plannedSets
            self.targetText = targetText
            self.unitRaw = unit.rawValue
            self.perSide = perSide
            self.restText = restText
            self.ringSetting = ringSetting
            self.tempo = tempo
            self.cue = cue
        }
    }

    @Model
    final class LibraryExercise {
        var id: UUID = UUID()
        var name: String = ""
        var unitRaw: String = MeasureUnit.reps.rawValue
        var perSide: Bool = false
        var cue: String = ""
        var notes: String = ""
        var setsText: String = "3"
        var plannedSets: Int = 3
        var targetText: String = "8-12"
        var restText: String = "1:30"
        var tempo: String = ""
        var ringSetting: String = ""
        var createdAt: Date = Date()

        init(name: String, unit: MeasureUnit = .reps, perSide: Bool = false) {
            self.id = UUID()
            self.name = name
            self.unitRaw = unit.rawValue
            self.perSide = perSide
            self.createdAt = .now
        }
    }

    @Model
    final class WorkoutSession {
        var id: UUID = UUID()
        var templateID: UUID?
        var templateName: String = ""
        var colorName: String = "blue"
        var startedAt: Date = Date()
        var finishedAt: Date?
        var isImported: Bool = false
        var note: String = ""
        @Relationship(deleteRule: .cascade, inverse: \SessionExercise.session)
        var exercises: [SessionExercise] = []

        init(templateID: UUID?, templateName: String, colorName: String, startedAt: Date, isImported: Bool = false) {
            self.id = UUID()
            self.templateID = templateID
            self.templateName = templateName
            self.colorName = colorName
            self.startedAt = startedAt
            self.isImported = isImported
        }
    }

    @Model
    final class SessionExercise {
        var id: UUID = UUID()
        var exerciseTemplateID: UUID?
        var libraryID: UUID?
        var name: String = ""
        var order: Int = 0
        var groupLabel: String = ""
        var setsText: String = ""
        var targetText: String = ""
        var unitRaw: String = MeasureUnit.reps.rawValue
        var perSide: Bool = false
        var restText: String = ""
        var tempo: String = ""
        var cue: String = ""
        var ringSetting: String = ""
        var note: String = ""
        @Relationship(deleteRule: .cascade, inverse: \SetEntry.exercise)
        var sets: [SetEntry] = []
        var session: WorkoutSession?

        init() {}
    }

    @Model
    final class SetEntry {
        var id: UUID = UUID()
        var order: Int = 0
        var value: Int?
        var exercise: SessionExercise?

        init(order: Int, value: Int? = nil) {
            self.id = UUID()
            self.order = order
            self.value = value
        }
    }

    @Model
    final class RotationReset {
        var id: UUID = UUID()
        var date: Date = Date()
        var weekRaw: Int = 0
        var weeksCompleted: Int?

        init(date: Date, week: RotationWeek, weeksCompleted: Int? = nil) {
            self.id = UUID()
            self.date = date
            self.weekRaw = week.rawValue
            self.weeksCompleted = weeksCompleted
        }
    }

    static func open(_ url: URL) throws -> ModelContainer {
        let schema = Schema([WorkoutTemplate.self, ExerciseTemplate.self, LibraryExercise.self,
                             WorkoutSession.self, SessionExercise.self, SetEntry.self, RotationReset.self])
        let config = ModelConfiguration(schema: schema, url: url)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
