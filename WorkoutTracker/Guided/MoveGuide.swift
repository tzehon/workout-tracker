import SafariServices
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
                        Image(systemName: "play.circle").font(.title2)
                        VStack(alignment: .leading) {
                            Text(move.name)
                            Text(move.group + " · " + move.prescription).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.accessibilityIdentifier("demo-" + move.id)
            }
        }
        .searchable(text: $query, prompt: "Find an exercise")
        .navigationTitle("Exercise videos")
        .sheet(item: $selected) { MoveGuide(item: $0, preferences: $preferences) }
    }
}

struct MoveGuide: View {
    let item: GuideInterval
    @Binding var preferences: GuidePreferences
    var apply: ((String, String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var choice: String?
    @State private var video: GuideMove?
    private let catalog = GuideCatalog.shared

    var body: some View {
        NavigationStack {
            if let base = catalog.move(item.step.base), let move = catalog.move(choice ?? item.move) {
                List {
                    Section {
                        Text(move.name).font(.title2.bold()).accessibilityIdentifier("demoTitle")
                        Text(move.cue)
                        Text(move.prescription).fontWeight(.semibold)
                        Button("Watch demonstration", systemImage: "play.rectangle.fill") {
                            video = move
                        }.accessibilityIdentifier("watchDemo")
                        Link("Open on YouTube", destination: move.demo)
                    } footer: { Text("Video playback requires an internet connection.") }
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
                                        choice = key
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
                    if !item.step.fixed && base.swaps.count > 1 {
                        Section {
                            Picker("Swap exercise", selection: Binding(get: { move.id }, set: { choice = $0 })) {
                                ForEach(base.swaps, id: \.self) { id in
                                    Text(catalog.move(id)?.name ?? id).tag(id)
                                }
                            }
                            if let apply {
                                Button("This session only") {
                                    apply(move.id, preferences.marks[move.id] ?? move.setting)
                                    dismiss()
                                }.accessibilityIdentifier("guideSwapOnce")
                            }
                            Button("Use in plan") {
                                preferences.choices[base.id] = move.id
                                apply?(move.id, preferences.marks[move.id] ?? move.setting)
                                dismiss()
                            }.accessibilityIdentifier("guideSwapPlan")
                        } footer: {
                            Text("Changes unlogged sets of " + base.name + ". The timer stays the same. Ring marks are remembered per exercise.")
                        }
                    }
                }
                .keyboardDismissButton()
                .navigationTitle("Exercise guide")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(item: $video) { DemoBrowser(url: $0.demo).ignoresSafeArea() }
            }
        }
    }
}
