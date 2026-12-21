import SwiftData
import SwiftUI

@main
struct WorkoutTrackerApp: App {
    let container: ModelContainer

    init() {
        // UI tests launch with -UITestReset to get a fresh, in-memory, freshly seeded store and
        // default settings. Adding -UITestKeepSettings keeps settings, to test they persist.
        let isUITest = CommandLine.arguments.contains("-UITestReset")
        let keepSettings = CommandLine.arguments.contains("-UITestKeepSettings")
        do {
            container = try AppSchema.makeContainer(inMemory: isUITest)
            if isUITest {
                if !keepSettings { UserDefaults.standard.removeObject(forKey: AppAppearance.storageKey) }
                let context = container.mainContext
                try Seeder.seed(context: context)
                try GuidedHistory.linkExistingExercises(in: context)
                // Simulate an upgrade with an unfinished workout still on the phone.
                if CommandLine.arguments.contains("-UITestUnfinished"),
                   let workout = try context.fetch(FetchDescriptor<WorkoutTemplate>()).first(where: { $0.name == "Push 1" }) {
                    SessionFactory.start(workout, context: context)
                    try context.save()
                }
            } else {
                try Seeder.prepare(context: container.mainContext)
            }
        } catch {
            fatalError("Could not open the workout store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @State private var backup = false
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    var body: some View {
        // Remove all model-backed navigation paths before any restore can delete rows.
        Group {
            if backup {
                BackupView { backup = false }
            } else {
                tabs
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }

    private var tabs: some View {
        TabView {
            Tab("Train", systemImage: "timer") { TrainView() }
            Tab("History", systemImage: "clock.arrow.circlepath") { HistoryView() }
            Tab("Progress", systemImage: "chart.xyaxis.line") { ProgressTabView() }
            Tab("More", systemImage: "ellipsis.circle") { MoreView { backup = true } }
        }
    }
}
