import AudioToolbox
import SwiftData
import SwiftUI

struct GuidedPlayer: View {
    @Binding var preferences: GuidePreferences
    let onExit: (GuidedRun?) -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @Query private var sessions: [WorkoutSession]
    @Query private var library: [LibraryExercise]
    @State private var run: GuidedRun
    @State private var now = Date.now
    @State private var reviewing = false
    @State private var complete = false
    @State private var guide: GuideInterval?
    @State private var error: String?
    @State private var started = false
    private let catalog = GuideCatalog.shared

    init(seed: GuidedRun, preferences: Binding<GuidePreferences>, onExit: @escaping (GuidedRun?) -> Void) {
        _preferences = preferences
        self.onExit = onExit
        _run = State(initialValue: seed)
    }

    private var left: Int { Int(ceil(run.timeLeft(now))) }
    private var upcoming: String {
        guard run.index + 1 < run.intervals.count else { return "Review workout" }
        let item = run.intervals[run.index + 1]
        let name = item.resolved?.name ?? "Rest"
        return name + " · " + GuideCache.time(item.step.seconds)
    }

    var body: some View {
        NavigationStack {
            Group {
                if reviewing || run.finished {
                    GuideReview(run: $run, complete: $complete, sessions: sessions, library: library)
                } else if let item = run.current {
                    ScrollView {
                        VStack(spacing: 18) {
                            ProgressView(value: Double(run.index), total: Double(run.intervals.count)).tint(.teal)
                            Text("\(item.block) · \(item.round) of \(item.rounds)").foregroundStyle(.secondary)
                            if let move = item.resolved {
                                movement(item, move)
                            } else {
                                Text("Rest").font(.largeTitle.bold())
                                dial(item)
                                if run.index + 1 < run.intervals.count,
                                   let next = run.intervals[run.index+1].resolved, !next.height.isEmpty {
                                    Text("Set up for " + next.name)
                                    MoveSetup(move: next, mark: run.mark(next))
                                }
                            }
                        }.padding().multilineTextAlignment(.center)
                    }
                    .safeAreaInset(edge: .bottom) { controls }
                }
            }
            .navigationTitle(run.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(reviewing && !run.finished ? "Back" : "Save & exit") {
                        if reviewing && !run.finished { reviewing = false }
                        else { pause(); onExit(run) }
                    }.accessibilityIdentifier("guideExit")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if reviewing || run.finished {
                        Button("Save") { save() }.accessibilityIdentifier("guideSave")
                    } else {
                        Button("Finish") {
                            pause()
                            complete = run.finished
                            reviewing = true
                        }.accessibilityIdentifier("guideFinish")
                    }
                }
            }
            .sheet(item: $guide) { item in
                MoveGuide(item: item, preferences: $preferences) { move, height in
                    run.change(base: item.step.base, to: move)
                    run.marks[move.id] = height
                    persist()
                }
            }
            .alert("Couldn’t save workout", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") {}
            } message: { Text(error ?? "") }
        }
        .onAppear {
            guard !started else { return }
            started = true
            now = .now
            run.catchUp(at: now)
            if run.finished { complete = true; reviewing = true; GuideAlerts.stop() }
            else { run.resume(at: now); refresh() }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: phase) { _, value in
            if value == .active { tick() } else { persist() }
        }
        .onChange(of: preferences.marks) { previous, updated in
            run.applyMarkChanges(from: previous, to: updated)
            persist()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                if !Task.isCancelled && phase == .active { tick() }
            }
        }
    }

    private func movement(_ item: GuideInterval, _ move: GuideMove) -> some View {
        VStack(spacing: 12) {
            Text(move.name).font(.system(.title, design: .rounded, weight: .bold))
                .accessibilityIdentifier("guideCurrentMove")
            if !item.step.note.isEmpty { Text(item.step.note).font(.subheadline) }
            if move.loggable && !item.step.fixed { Text(move.prescription).font(.headline) }
            MoveSetup(move: move, mark: run.mark(move))
            dial(item)
            if move.loggable && !item.step.fixed { setControls(item, move) }
            Button(move.video.isEmpty ? "Exercise & swaps" : "Video & variations", systemImage: move.video.isEmpty ? "info.circle" : "play.circle") { pause(); guide = item }
                .accessibilityIdentifier("guideVideo")
            Text(move.cue).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func dial(_ item: GuideInterval) -> some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 12)
            Circle().trim(from: 0, to: min(1, run.timeLeft(now) / Double(item.step.seconds)))
                .stroke(.teal, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack {
                Text(GuideCache.time(left)).font(.system(size: 48, weight: .bold, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityIdentifier("guideClock")
                Text(run.began == nil ? "Paused" : "Remaining").font(.caption)
            }.padding()
        }.frame(width: 186, height: 186).padding(.vertical, 8)
    }

    private func setControls(_ item: GuideInterval, _ move: GuideMove) -> some View {
        let history = GuidedHistory.history(move, sessions: sessions, library: library)
        let past = history.performances
        let value = run.sets[item.id]
        return VStack(spacing: 6) {
            HStack(spacing: 20) {
                Button("Less", systemImage: "minus.circle.fill") {
                    run.sets[item.id] = (value ?? 0) <= 1 ? nil : (value ?? 1) - 1
                    persist()
                }.labelStyle(.iconOnly)
                Text(value.map { String($0) } ?? "–").monospacedDigit().frame(minWidth: 52)
                Button("More", systemImage: "plus.circle.fill") {
                    run.sets[item.id] = min(999, (value ?? 0) + 1)
                    persist()
                }.labelStyle(.iconOnly).accessibilityIdentifier("guideIncrement")
            }.font(.largeTitle).buttonStyle(.borderless)
            if let last = past.first {
                Text("Last · " + Format.values(last.setValues, unit: move.unit)).font(.caption)
                if let previous = run.previousValue(for: item, from: last, library: library) {
                    Button("Use last") { run.sets[item.id] = previous; persist() }
                }
            }
            PreviousNotes(history: history)
            if let next = move.progression(after: past, sets: item.rounds, mark: run.mark(move)),
               let suggestion = catalog.move(next) {
                Text("Ready to try " + suggestion.name).font(.subheadline.bold()).foregroundStyle(.teal)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Text("Next · " + upcoming).font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 18) {
                Button("Previous", systemImage: "backward.end.fill") { skip(-1) }
                    .labelStyle(.iconOnly).disabled(run.index == 0)
                Button {
                    if run.began != nil { pause() }
                    else { now = .now; run.resume(at: now); refresh() }
                } label: {
                    Label(run.began == nil ? "Resume" : "Pause", systemImage: run.began == nil ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).tint(.teal).accessibilityIdentifier("guidePause")
                Button("Next", systemImage: "forward.end.fill") { skip(1) }
                    .labelStyle(.iconOnly).accessibilityIdentifier("guideNext")
            }.controlSize(.large).buttonStyle(.bordered)
        }.padding().background(.regularMaterial)
    }

    private func persist() { GuideCache.save(run, as: "session") }
    private func refresh() {
        persist()
        UIApplication.shared.isIdleTimerDisabled = run.began != nil
        if run.finished { complete = true; reviewing = true }
        GuideAlerts.sync(run, preferences: preferences)
    }
    private func tick() {
        guard run.began != nil else { return }
        now = .now
        if run.timeLeft(now) <= 0 {
            run.catchUp(at: now)
            if preferences.sound { AudioServicesPlaySystemSound(1057) }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            refresh()
        }
    }
    private func pause() { now = .now; run.pause(at: now); refresh() }
    private func skip(_ offset: Int) { now = .now; run.skip(offset, at: now); refresh() }
    private func save() {
        if (!run.km.isEmpty && GuidedHistory.number(run.km) == nil) ||
            (!run.reach.isEmpty && GuidedHistory.number(run.reach) == nil) {
            error = "Use positive numbers for distance and reach, or leave them blank."
            return
        }
        do {
            let writer = ModelContext(context.container)
            try GuidedHistory.record(run, complete: complete, in: writer)
            GuideAlerts.stop()
            onExit(nil)
        } catch { self.error = error.localizedDescription }
    }
}

struct GuideReview: View {
    @Binding var run: GuidedRun
    @Binding var complete: Bool
    let sessions: [WorkoutSession]
    let library: [LibraryExercise]

    var body: some View {
        Form {
            Section("Workout summary") {
                LabeledContent("Active timer", value: GuideCache.time(Int(run.elapsed)))
                Toggle("Count as complete", isOn: $complete).accessibilityIdentifier("guideComplete")
                if run.gym {
                    TextField("Distance in km", text: $run.km).keyboardType(.decimalPad)
                        .accessibilityIdentifier("guideDistance")
                }
                if run.day != 1 {
                    TextField("Pancake reach in cm", text: $run.reach).keyboardType(.decimalPad)
                        .accessibilityIdentifier("guideReach")
                    Text("Measure from the same seat mark at the same leg width.").font(.caption)
                }
                TextField("Workout notes", text: $run.note, axis: .vertical)
            }
            ForEach(run.reviewMoves, id: \.self) { move in fields(move) }
        }
        .keyboardDismissButton()
        .onChange(of: run.sets) { _, _ in persist() }
        .onChange(of: run.notes) { _, _ in persist() }
        .onChange(of: run.marks) { _, _ in persist() }
        .onChange(of: run.note) { _, _ in persist() }
        .onChange(of: run.km) { _, _ in persist() }
        .onChange(of: run.reach) { _, _ in persist() }
    }

    private func persist() { GuideCache.save(run, as: "session") }

    private func fields(_ move: GuideMove) -> some View {
        let rows = run.strength.filter { $0.resolved == move }
        let history = GuidedHistory.history(move, sessions: sessions, library: library)
        return Section(move.name) {
            if let last = history.performances.first {
                Button("Use last · " + Format.values(last.setValues, unit: last.unit)) {
                    run.useLast(last, for: move, library: library)
                }
            }
            HStack {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    TextField("Set \(index + 1)", text: Binding(
                        get: { run.sets[row.id].map { String($0) } ?? "" },
                        set: { run.sets[row.id] = Int($0.filter(\.isNumber).prefix(3)) }
                    )).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("guideSet-\(row.id)")
                }
            }
            Text(move.prescription + " · Leave skipped sets blank").font(.caption)
            if !move.height.isEmpty {
                LabeledContent("Rings") {
                    TextField("Mark", text: Binding(get: { run.mark(move) }, set: { run.marks[move.id] = $0 }))
                        .multilineTextAlignment(.trailing)
                }
            }
            PreviousNotes(history: history)
            if let note = history.lastNote, (run.notes[move.id] ?? "").isEmpty {
                Button("Use previous note") { run.notes[move.id] = note }
            }
            TextField("Exercise notes", text: Binding(get: { run.notes[move.id] ?? "" },
                                                      set: { run.notes[move.id] = $0 }), axis: .vertical)
        }
    }
}

private struct PreviousNotes: View {
    let history: GuidedHistory.ExerciseHistory

    var body: some View {
        Group {
            if !history.libraryNote.isEmpty { Text("Library · " + history.libraryNote) }
            if let note = history.lastNote { Text("Previous note · " + note) }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}
