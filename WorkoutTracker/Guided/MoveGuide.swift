import SafariServices
import SwiftData
import SwiftUI

struct MoveSetup: View {
    let move: GuideMove
    let mark: String

    var body: some View {
        if !move.height.isEmpty || !move.tempo.isEmpty {
            HStack {
                if !move.height.isEmpty { Pill(text: "Rings · " + (mark.isEmpty ? move.height : mark), color: .teal) }
                if !move.tempo.isEmpty { Pill(text: move.tempo) }
            }
        }
    }
}

private struct DemoBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct GuideDirectory: View {
    @Binding var preferences: GuidePreferences
    @State private var query = ""
    @State private var selected: GuideInterval?
    @State private var group = "All"

    var body: some View {
        let moves = GuideCatalog.shared.moves.filter {
            (group == "All" || $0.group == group) &&
            (query.isEmpty || ($0.name + " " + $0.library).localizedCaseInsensitiveContains(query))
        }.sorted { $0.name < $1.name }
        List {
            Picker("Category", selection: $group) {
                ForEach(["All","Pull","Push","Legs","Core","Mobility","Cardio"], id: \.self) { Text($0) }
            }
            ForEach(moves) { move in
                Button {
                    selected = GuideInterval(id: 0, block: "", round: 1, rounds: 1,
                                             step: GuideStep(move.id, 0, fixed: true), move: move.id)
                } label: {
                    HStack {
                        Image(systemName: move.video.isEmpty ? "info.circle" : "play.circle").font(.title2)
                        VStack(alignment: .leading) {
                            Text(move.name)
                            Text(move.group + " · " + move.prescription).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.accessibilityIdentifier("demo-" + move.id)
            }
        }
        .searchable(text: $query, prompt: "Find an exercise")
        .navigationTitle("Exercise guides")
        .sheet(item: $selected) { MoveGuide(item: $0, preferences: $preferences) }
    }
}

struct MoveGuide: View {
    let item: GuideInterval
    @Binding var preferences: GuidePreferences
    var apply: ((GuideMove, String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var choice: GuideMove?
    @State private var picking = false
    @State private var problem = ""
    @State private var video: GuideMove?
    private let catalog = GuideCatalog.shared

    var body: some View {
        NavigationStack {
            if let base = catalog.move(item.step.base), let move = choice ?? item.resolved {
                List {
                    Section {
                        Text(move.name).font(.title2.bold()).accessibilityIdentifier("demoTitle")
                        Text(move.cue)
                        Text(move.prescription).fontWeight(.semibold)
                        if !move.video.isEmpty {
                            Button("Watch demonstration", systemImage: "play.rectangle.fill") {
                                video = move
                            }.accessibilityIdentifier("watchDemo")
                            Link("Open on YouTube", destination: move.demo)
                        }
                    } footer: {
                        Text(move.video.isEmpty ? "No video is linked to this exercise." : "Video playback requires an internet connection.")
                    }
                    ExerciseRecordSection(move: move)
                    if !item.step.fixed { swaps(base, move) }
                    if !move.height.isEmpty {
                        Section {
                            Text(move.height)
                            TextField("Strap marks or cm", text: Binding(
                                get: { preferences.marks[move.id] ?? move.setting },
                                set: { preferences.marks[move.id] = String($0.prefix(36)) }
                            )).accessibilityIdentifier("guideHeight")
                            if !move.setting.isEmpty {
                                Button("Restore tracker mark · " + move.setting) { preferences.marks[move.id] = nil }
                            }
                        } header: { Text("Ring height") } footer: {
                            Text("These are personal strap labels. Check the anchor, pins, straps and clearance before loading.")
                        }
                    }
                    if !move.tempo.isEmpty {
                        Section("Tempo · " + move.tempo) {
                            Text("Read the four beats as lower, pause, lift, hold. Digits are seconds. X means lift with intent.")
                        }
                    }
                    if base.ladder.count > 1 {
                        Section("Easier to harder") {
                            ForEach(base.ladder, id: \.self) { key in
                                if let option = catalog.move(key) {
                                    Button {
                                        choice = option
                                    } label: {
                                        HStack {
                                            Text(option.name)
                                            Spacer()
                                            if key == move.id { Image(systemName: "checkmark") }
                                        }
                                    }.accessibilityIdentifier("level-" + key)
                                }
                            }
                        }
                    }
                }
                .keyboardDismissButton()
                .navigationTitle("Exercise guide")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(isPresented: $picking) {
                    LibraryPicker(title: "Choose exercise") { entry in
                        do {
                            try context.save()
                            choice = GuideMove.snapshot(entry)
                            problem = ""
                        } catch { problem = error.localizedDescription }
                    }
                }
                .sheet(item: $video) { DemoBrowser(url: $0.demo).ignoresSafeArea() }
            }
        }
    }

    private func swaps(_ base: GuideMove, _ move: GuideMove) -> some View {
        Section {
            Button("Choose from library", systemImage: "books.vertical") { picking = true }
                .accessibilityIdentifier("guideLibrary")
            if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
            if move.sourceID != nil {
                Button("Return to " + base.name) { choice = base }
            } else if base.swaps.count > 1 {
                Picker("Swap exercise", selection: Binding(get: { move.id }, set: { choice = catalog.move($0) })) {
                    ForEach(base.swaps, id: \.self) { id in
                        Text(catalog.move(id)?.name ?? id).tag(id)
                    }
                }
            }
            if let apply {
                Button("This session only") {
                    apply(move, preferences.marks[move.id] ?? move.setting)
                    dismiss()
                }.accessibilityIdentifier("guideSwapOnce")
            }
            Button("Use in plan") {
                preferences.choices[base.id] = move.id
                apply?(move, preferences.marks[move.id] ?? move.setting)
                dismiss()
            }.accessibilityIdentifier("guideSwapPlan")
        } footer: {
            Text("Replace unlogged sets of " + base.name + ". The timer stays the same. Use in plan also updates future workouts.")
        }
    }
}

private struct ExerciseRecordSection: View {
    let move: GuideMove
    @Query private var sessions: [WorkoutSession]
    @Query private var library: [LibraryExercise]

    var body: some View {
        let history = GuidedHistory.history(move, sessions: sessions, library: library)
        if !history.libraryNote.isEmpty || !history.records.isEmpty {
            Section("Your history") {
                if !history.libraryNote.isEmpty { Text(history.libraryNote) }
                DisclosureGroup("Previous sets and notes") {
                    ForEach(history.records) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.date.longDate).font(.caption).foregroundStyle(.secondary)
                            if let last = record.performance {
                                Text(Format.values(last.setValues, unit: last.unit))
                            }
                            if !record.note.isEmpty { Text(record.note) }
                        }
                    }
                }
                .accessibilityIdentifier("guideHistory")
            }
        }
    }
}
