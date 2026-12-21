import SwiftData
import SwiftUI

private enum MoreRoute: Hashable {
    case library
}

struct MoreView: View {
    let openBackup: () -> Void
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink(value: MoreRoute.library) {
                        Label("Exercise Library", systemImage: "books.vertical")
                    }
                    .accessibilityIdentifier("exerciseLibrary")
                }
                Section("Settings") {
                    Picker(selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Label(option.title, systemImage: option.icon).tag(option)
                        }
                    } label: {
                        Label("Appearance", systemImage: "circle.lefthalf.filled")
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("appearancePicker")
                    Button("Backup & Restore", systemImage: "externaldrive", action: openBackup)
                        .accessibilityIdentifier("openBackup")
                }
            }
            .navigationTitle("More")
            .navigationDestination(for: LibraryExercise.self) { LibraryEditView(entry: $0) }
            .navigationDestination(for: MoreRoute.self) { _ in LibraryView() }
        }
    }
}
