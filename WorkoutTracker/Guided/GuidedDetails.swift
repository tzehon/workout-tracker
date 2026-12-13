import HealthKit
import SwiftData
import SwiftUI

struct GuidedDetails: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @State private var saving = false
    @State private var status = ""

    var body: some View {
        Section("Rings & Running") {
            LabeledContent("Training week", value: String(session.guidedWeek ?? 1))
            LabeledContent("Timer", value: GuideCache.time(session.guidedDuration ?? 0))
            if !session.isImported { Toggle("Count as complete", isOn: $session.guidedComplete) }
            if session.guidedDay == 1 || session.guidedDay == 3 {
                measure("Distance (km)", value: $session.kilometres)
            }
            if session.guidedDay != 1 { measure("Pancake reach (cm)", value: $session.reachCM) }
            if session.healthSaved {
                Label("Saved to Apple Health", systemImage: "checkmark.circle")
                Text("Edits and deletions here only affect Workouts.").font(.footnote)
            } else if !session.isImported && (session.guidedDuration ?? 0) > 0 && HKHealthStore.isHealthDataAvailable() {
                Button("Save workout to Apple Health", systemImage: "heart") {
                    saving = true
                    Task { await writeWorkout() }
                }.disabled(saving)
                Text("Exports the timed session as mixed cardio or functional strength. No Health data is read.")
                    .font(.footnote).foregroundStyle(.secondary)
                if !status.isEmpty { Text(status).font(.footnote) }
            }
        }
    }

    private func measure(_ label: String, value: Binding<Double?>) -> some View {
        GuidedMeasure(label: label, value: value)
    }

    private func writeWorkout() async {
        defer { saving = false }
        guard !session.healthSaved, let seconds = session.guidedDuration, seconds > 0 else { return }
        let store = HKHealthStore()
        let type = HKObjectType.workoutType()
        let config = HKWorkoutConfiguration()
        config.activityType = (session.guidedDay == 3 || session.kilometres != nil) ? .mixedCardio : .functionalStrengthTraining
        config.locationType = .indoor
        let start = session.startedAt
        let syncID = "guide-" + session.id.uuidString
        do {
            try await store.requestAuthorization(toShare: [type], read: [])
            guard store.authorizationStatus(for: type) == .sharingAuthorized else {
                status = "Allow Workouts to write workouts in Health to export."
                return
            }
            let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
            try await builder.beginCollection(at: start)
            try await builder.addMetadata([HKMetadataKeySyncIdentifier: syncID, HKMetadataKeySyncVersion: 1])
            try await builder.endCollection(at: start.addingTimeInterval(Double(seconds)))
            _ = try await builder.finishWorkout()
            guard session.modelContext != nil else { return }
            session.healthSaved = true
            try context.save()
        } catch { status = error.localizedDescription }
    }
}

private struct GuidedMeasure: View {
    let label: String
    @Binding var value: Double?
    @State private var input = ""
    var body: some View {
        LabeledContent(label) {
            TextField(label, text: $input).multilineTextAlignment(.trailing).keyboardType(.decimalPad)
                .onAppear { if let value { input = String(value) } }
                .onChange(of: input) { _, text in
                    if text.isEmpty { value = nil }
                    else if let number = GuidedHistory.number(text) { value = number }
                }
        }
    }
}
