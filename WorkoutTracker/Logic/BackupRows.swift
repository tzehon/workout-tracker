import Foundation
import SwiftData

// Version 1 is a portable snapshot. Keep these field names stable across schema changes.
// Use UUIDs for relationships so the file is independent of SQLite row identifiers.
extension WorkoutBackup {
    struct WorkoutTemplateRow: Codable, Identifiable {
        let id: UUID
        let name: String
        let order: Int
        let colorName: String
        let inWeekA: Bool
        let inWeekB: Bool
        let weekAPosition: Int?
        let weekBPosition: Int?

        init(_ value: WorkoutTemplate) {
            self.id = value.id
            self.name = value.name
            self.order = value.order
            self.colorName = value.colorName
            self.inWeekA = value.inWeekA
            self.inWeekB = value.inWeekB
            self.weekAPosition = value.weekAPosition
            self.weekBPosition = value.weekBPosition
        }

        func make() -> WorkoutTemplate {
            let model = WorkoutTemplate(name: name, order: order, colorName: colorName, inWeekA: inWeekA, inWeekB: inWeekB)
            model.id = id
            model.weekAPosition = weekAPosition
            model.weekBPosition = weekBPosition
            return model
        }
    }

    struct ExerciseTemplateRow: Codable, Identifiable {
        let id: UUID
        let name: String
        let order: Int
        let groupLabel: String
        let setsText: String
        let plannedSets: Int
        let targetText: String
        let unitRaw: String
        let perSide: Bool
        let restText: String
        let ringSetting: String
        let tempo: String
        let cue: String
        let libraryID: UUID?
        let parent: UUID?

        init(_ value: ExerciseTemplate) {
            self.id = value.id
            self.name = value.name
            self.order = value.order
            self.groupLabel = value.groupLabel
            self.setsText = value.setsText
            self.plannedSets = value.plannedSets
            self.targetText = value.targetText
            self.unitRaw = value.unitRaw
            self.perSide = value.perSide
            self.restText = value.restText
            self.ringSetting = value.ringSetting
            self.tempo = value.tempo
            self.cue = value.cue
            self.libraryID = value.libraryID
            parent = value.workout?.id
        }

        func make() -> ExerciseTemplate {
            let model = ExerciseTemplate(name: name, order: order, setsText: setsText, plannedSets: plannedSets, targetText: targetText, restText: restText)
            model.id = id
            model.groupLabel = groupLabel
            model.unitRaw = unitRaw
            model.perSide = perSide
            model.ringSetting = ringSetting
            model.tempo = tempo
            model.cue = cue
            model.libraryID = libraryID
            return model
        }
    }

    struct LibraryExerciseRow: Codable, Identifiable {
        let guideKey: String?
        let id: UUID
        let name: String
        let unitRaw: String
        let perSide: Bool
        let cue: String
        let notes: String
        let setsText: String
        let plannedSets: Int
        let targetText: String
        let restText: String
        let tempo: String
        let ringSetting: String
        let createdAt: Date

        init(_ value: LibraryExercise) {
            self.guideKey = value.guideKey
            self.id = value.id
            self.name = value.name
            self.unitRaw = value.unitRaw
            self.perSide = value.perSide
            self.cue = value.cue
            self.notes = value.notes
            self.setsText = value.setsText
            self.plannedSets = value.plannedSets
            self.targetText = value.targetText
            self.restText = value.restText
            self.tempo = value.tempo
            self.ringSetting = value.ringSetting
            self.createdAt = value.createdAt
        }

        func make() -> LibraryExercise {
            let model = LibraryExercise(name: name)
            model.guideKey = guideKey
            model.id = id
            model.unitRaw = unitRaw
            model.perSide = perSide
            model.cue = cue
            model.notes = notes
            model.setsText = setsText
            model.plannedSets = plannedSets
            model.targetText = targetText
            model.restText = restText
            model.tempo = tempo
            model.ringSetting = ringSetting
            model.createdAt = createdAt
            return model
        }
    }

    struct WorkoutSessionRow: Codable, Identifiable {
        let guidedWeek: Int?
        let guidedDay: Int?
        let guidedComplete: Bool
        let guidedDuration: Int?
        let kilometres: Double?
        let reachCM: Double?
        let healthSaved: Bool
        let id: UUID
        let templateID: UUID?
        let templateName: String
        let colorName: String
        let startedAt: Date
        let finishedAt: Date?
        let isImported: Bool
        let note: String

        init(_ value: WorkoutSession) {
            self.guidedWeek = value.guidedWeek
            self.guidedDay = value.guidedDay
            self.guidedComplete = value.guidedComplete
            self.guidedDuration = value.guidedDuration
            self.kilometres = value.kilometres
            self.reachCM = value.reachCM
            self.healthSaved = value.healthSaved
            self.id = value.id
            self.templateID = value.templateID
            self.templateName = value.templateName
            self.colorName = value.colorName
            self.startedAt = value.startedAt
            self.finishedAt = value.finishedAt
            self.isImported = value.isImported
            self.note = value.note
        }

        func make() -> WorkoutSession {
            let model = WorkoutSession(templateID: templateID, templateName: templateName, colorName: colorName, startedAt: startedAt)
            model.guidedWeek = guidedWeek
            model.guidedDay = guidedDay
            model.guidedComplete = guidedComplete
            model.guidedDuration = guidedDuration
            model.kilometres = kilometres
            model.reachCM = reachCM
            model.healthSaved = healthSaved
            model.id = id
            model.finishedAt = finishedAt
            model.isImported = isImported
            model.note = note
            return model
        }
    }

    struct SessionExerciseRow: Codable, Identifiable {
        let id: UUID
        let exerciseTemplateID: UUID?
        let libraryID: UUID?
        let name: String
        let order: Int
        let groupLabel: String
        let setsText: String
        let targetText: String
        let unitRaw: String
        let perSide: Bool
        let restText: String
        let tempo: String
        let cue: String
        let ringSetting: String
        let note: String
        let parent: UUID?

        init(_ value: SessionExercise) {
            self.id = value.id
            self.exerciseTemplateID = value.exerciseTemplateID
            self.libraryID = value.libraryID
            self.name = value.name
            self.order = value.order
            self.groupLabel = value.groupLabel
            self.setsText = value.setsText
            self.targetText = value.targetText
            self.unitRaw = value.unitRaw
            self.perSide = value.perSide
            self.restText = value.restText
            self.tempo = value.tempo
            self.cue = value.cue
            self.ringSetting = value.ringSetting
            self.note = value.note
            parent = value.session?.id
        }

        func make() -> SessionExercise {
            let model = SessionExercise(library: LibraryExercise(name: name), order: order)
            model.id = id
            model.exerciseTemplateID = exerciseTemplateID
            model.libraryID = libraryID
            model.groupLabel = groupLabel
            model.setsText = setsText
            model.targetText = targetText
            model.unitRaw = unitRaw
            model.perSide = perSide
            model.restText = restText
            model.tempo = tempo
            model.cue = cue
            model.ringSetting = ringSetting
            model.note = note
            return model
        }
    }

    struct SetEntryRow: Codable, Identifiable {
        let id: UUID
        let order: Int
        let value: Int?
        let parent: UUID?

        init(_ value: SetEntry) {
            self.id = value.id
            self.order = value.order
            self.value = value.value
            parent = value.exercise?.id
        }

        func make() -> SetEntry {
            let model = SetEntry(order: order, value: value)
            model.id = id
            return model
        }
    }

    struct RotationResetRow: Codable, Identifiable {
        let id: UUID
        let date: Date
        let weekRaw: Int
        let weeksCompleted: Int?

        init(_ value: RotationReset) {
            self.id = value.id
            self.date = value.date
            self.weekRaw = value.weekRaw
            self.weeksCompleted = value.weeksCompleted
        }

        func make() -> RotationReset {
            let model = RotationReset(date: date, week: RotationWeek(rawValue: weekRaw) ?? .a)
            model.id = id
            model.weekRaw = weekRaw
            model.weeksCompleted = weeksCompleted
            return model
        }
    }
}
