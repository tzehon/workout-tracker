import Charts
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum GuideCache {
    static let testing = CommandLine.arguments.contains("-UITestReset")
    static func load<T: Decodable>(_ key: String, as: T.Type) -> T? {
        guard !testing, let data = UserDefaults.standard.data(forKey: "guided." + key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    static func save<T: Encodable>(_ value: T?, as key: String) {
        guard !testing else { return }
        let data = value.flatMap { try? JSONEncoder().encode($0) }
        UserDefaults.standard.set(data, forKey: "guided." + key)
    }
    static func time(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

struct TrainView: View {
    @Query private var sessions: [WorkoutSession]

    var body: some View {
        TrainingScheduleView(sessions: sessions, history: GuidedHistory.Schedule(sessions))
    }
}

private struct TrainingScheduleView: View {
    let sessions: [WorkoutSession]
    let history: GuidedHistory.Schedule
    @Query private var library: [LibraryExercise]
    @State private var preferences = GuideCache.load("preferences", as: GuidePreferences.self) ?? GuidePreferences()
    @State private var draft = GuideCache.load("session", as: GuidedRun.self)
    @State private var selectedDay: Int?
    @State private var previewWeek: Int?
    @State private var presented: GuidedRun?
    @State private var selected: GuideInterval?
    @State private var options = false
    @State private var discard = false
    @State private var importing = false
    @State private var report = ""
    @Environment(\.modelContext) private var context

    private var current: Int { history.currentWeek }
    private var week: Int { previewWeek ?? current }
    private var done: Set<Int> { history.completed(week: week) }
    private var day: Int { selectedDay ?? (0...3).first { !done.contains($0) } ?? 0 }
    private func plan(_ d: Int) -> GuidePlan? {
        GuideCatalog.shared.plan(week: week, day: d, mode: preferences.mode(d))
    }

    var body: some View {
        NavigationStack {
            List {
                if let saved = draft {
                    Section("In progress") {
                        Button { presented = saved } label: {
                            Label("Resume " + saved.title, systemImage: "play.circle.fill")
                        }.accessibilityIdentifier("resumeGuide")
                        Button("Discard saved timer", role: .destructive) { discard = true }
                    }
                }
                if let workout = plan(day) {
                    hero(workout)
                    schedule
                    variants
                    breakdown(workout)
                    Section("Training record") {
                        Button("Import site history", systemImage: "square.and.arrow.down") { importing = true }
                        if !report.isEmpty { Text(report).font(.footnote) }
                        NavigationLink("Distance & pancake reach") { GuidedMetrics() }
                        NavigationLink("Exercise guides") { GuideDirectory(preferences: $preferences) }
                    }
                } else {
                    ContentUnavailableView("Training plan unavailable", systemImage: "figure.run")
                }
            }
            .navigationTitle("Train")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let count = try SiteHistory.restore(from: url, in: context.container)
                    report = "Imported " + plural(count, "session") + " without changing your rotation."
                } catch { report = error.localizedDescription }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Guides", systemImage: "book") { options = true }
                        .accessibilityIdentifier("guideVideos")
                }
            }
            .sheet(isPresented: $options) {
                NavigationStack {
                    GuideDirectory(preferences: $preferences)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { options = false } } }
                }
            }
            .sheet(item: $selected) { item in
                MoveGuide(item: item, preferences: $preferences)
            }
            .fullScreenCover(item: $presented) { seed in
                GuidedPlayer(seed: seed, preferences: $preferences) { saved in
                    draft = saved
                    GuideCache.save(saved, as: "session")
                    if saved == nil { selectedDay = nil; previewWeek = nil }
                    presented = nil
                }
            }
            .confirmationDialog("Discard this timer and its unsaved sets?", isPresented: $discard) {
                Button("Discard", role: .destructive) {
                    draft = nil
                    GuideCache.save(draft, as: "session")
                    GuideAlerts.stop()
                }
            }
            .onChange(of: preferences) { _, value in GuideCache.save(value, as: "preferences") }
            .onAppear {
                if let saved = draft, sessions.contains(where: { $0.id == saved.id }) {
                    draft = nil
                    GuideCache.save(draft, as: "session")
                }
            }
        }
    }

    private func hero(_ plan: GuidePlan) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                Label("RINGS & RUNNING  /  " + GuideCatalog.days[day].uppercased(), systemImage: "figure.gymnastics")
                    .font(.caption.bold()).foregroundStyle(.teal)
                Text(plan.name).font(.system(.largeTitle, design: .rounded, weight: .bold))
                HStack {
                    Label("\(plan.duration / 60) min", systemImage: "timer")
                    Spacer()
                    Label(plan.gym ? "Condo gym" : "Home", systemImage: plan.gym ? "building.2" : "house")
                }.font(.subheadline)
                if draft == nil {
                    Button {
                        let run = GuidedRun(plan: plan, day: day, week: week, preferences: preferences, library: library)
                        presented = run
                    } label: {
                        Label("Start workout", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(.teal)
                    .accessibilityIdentifier("startGuide")
                }
            }.padding(.vertical, 6)
        }
    }

    private var schedule: some View {
        Section {
            Picker("Training week", selection: Binding(get: { week }, set: { previewWeek = $0; selectedDay = nil })) {
                ForEach(1...max(8, current), id: \.self) { w in
                    Text("Week \(w) · \(w.isMultiple(of: 2) ? "B" : "A")").tag(w)
                }
            }
            ProgressView(value: Double(done.count), total: 4) {
                Text("\(done.count) of 4 complete").font(.caption)
            }.tint(.teal)
            ForEach(0...3, id: \.self) { index in
                Button { selectedDay = index } label: {
                    HStack {
                        Text(String(GuideCatalog.days[index].prefix(3))).font(.subheadline.bold()).frame(width: 38, alignment: .leading)
                        Text(plan(index)?.name ?? "").foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: done.contains(index) ? "checkmark.circle.fill" : day == index ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(day == index || done.contains(index) ? Color.teal : Color.secondary)
                    }
                }.accessibilityIdentifier("guideDay-\(index)")
            }
        } footer: {
            Text("Finish all four in any order to alternate A and B. For the original program, go to More → Today. It advances separately.")
        }
    }

    private var choices: [(String,String)] {
        var items = [("standard", day == 3 ? "Progressive pancake" : "Site plan"), ("balanced","With accessories"), ("classic","Original routine")]
        if day == 1 { items += [("hybrid","Bullbar + rows"), ("gym","Condo gym intervals")] }
        if day == 3 { items += [("interval","Run / walk"), ("incline","Incline walk")] }
        return items
    }

    private var variants: some View {
        Section("Training options") {
            Toggle("Accessory plan for all days", isOn: Binding(get: { preferences.balanced }, set: { enabled in
                preferences.balanced = enabled
                preferences.modes.removeAll()
            }))
            Picker("This day", selection: Binding(get: { preferences.mode(day) }, set: { preferences.modes[day] = $0 })) {
                ForEach(choices, id: \.0) { choice in Text(choice.1).tag(choice.0) }
            }
            Toggle("Interval chimes", isOn: $preferences.sound)
            Toggle("Lock Screen timer", isOn: $preferences.live)
            Toggle("Background interval alerts", isOn: $preferences.reminders)
                .onChange(of: preferences.reminders) { _, enabled in
                    if enabled { Task { preferences.reminders = await GuideAlerts.ask() } }
                }
        }
    }

    private func breakdown(_ plan: GuidePlan) -> some View {
        let items = plan.timeline(choices: preferences.choices, library: library)
        return ForEach(plan.blocks, id: \.name) { block in
            Section {
                ForEach(items.filter { $0.block == block.name && $0.round == 1 }) { item in
                    if let move = item.resolved {
                        Button { selected = item } label: {
                            HStack {
                                Image(systemName: move.video.isEmpty ? "info.circle" : "play.circle").font(.title3)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(move.name).fontWeight(.medium)
                                    if !item.step.fixed && move.loggable {
                                        Text(move.prescription).font(.caption).foregroundStyle(.secondary)
                                    }
                                    if !item.step.note.isEmpty {
                                        Text(item.step.note).font(.caption).foregroundStyle(.secondary)
                                    }
                                    MoveSetup(move: move, mark: preferences.marks[move.id] ?? move.setting)
                                }
                                Spacer()
                                Text(GuideCache.time(item.step.seconds)).font(.caption.monospacedDigit())
                            }
                        }.accessibilityIdentifier("guideMove-" + item.step.base)
                    } else {
                        LabeledContent("Rest", value: GuideCache.time(item.step.seconds)).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("\(block.name) · \(block.rounds)× · \(GuideCache.time(block.duration))")
            }
        }
    }
}

struct GuidedMetrics: View {
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @State private var distance = true
    var body: some View {
        let logs = sessions.filter { $0.isFinished && $0.guidedWeek != nil }
        let points = logs.filter { (distance ? $0.kilometres : $0.reachCM) != nil }
        List {
            Section("Guided training") {
                LabeledContent("Completed", value: String(logs.filter(\.guidedComplete).count))
                LabeledContent("Minutes", value: String(logs.reduce(0) { $0 + ($1.guidedDuration ?? 0) } / 60))
            }
            Picker("Measure", selection: $distance) {
                Text("Distance · km").tag(true)
                Text("Reach · cm").tag(false)
            }.pickerStyle(.segmented)
            if points.isEmpty {
                Text("Record this measure when saving a guided workout.").foregroundStyle(.secondary)
            } else {
                Chart(points) { session in
                    let value = (distance ? session.kilometres : session.reachCM) ?? 0
                    LineMark(x: .value("Date", session.startedAt), y: .value("Value", value))
                    PointMark(x: .value("Date", session.startedAt), y: .value("Value", value))
                }.frame(height: 210)
                ForEach(points.reversed()) { session in
                    let value = (distance ? session.kilometres : session.reachCM) ?? 0
                    LabeledContent(session.startedAt.longDate, value: value.formatted() + (distance ? " km" : " cm"))
                }
            }
        }.navigationTitle("Guided progress")
    }
}
