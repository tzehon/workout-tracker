import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private nonisolated struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct BackupView: View {
    let close: () -> Void
    @Environment(\.modelContext) private var context
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var candidate: WorkoutBackup?
    @State private var confirm = false
    @State private var message = ""
    @State private var hasUndo = FileManager.default.fileExists(atPath: WorkoutBackup.currentRecovery(WorkoutBackup.recoveryURL).path)

    var body: some View {
        NavigationStack {
            List {
                if !message.isEmpty {
                    Section { Text(message).accessibilityIdentifier("backupStatus") }
                }
                Section {
                    Button("Save backup to Files", systemImage: "square.and.arrow.up") {
                        perform {
                            document = BackupDocument(try WorkoutBackup(context: context).encoded())
                            exporting = true
                        }
                    }.accessibilityIdentifier("saveBackup")
                } header: { Text("Full backup") } footer: {
                    Text("Includes your programme, exercise library, notes, sets, history, settings and saved timer. The file is unencrypted. Store it privately.")
                }
                Section {
                    Button("Choose backup", systemImage: "folder") { importing = true }
                        .accessibilityIdentifier("chooseBackup")
                    if hasUndo {
                        Button("Review pre-restore copy", systemImage: "arrow.uturn.backward") {
                            perform {
                                let url = WorkoutBackup.currentRecovery(WorkoutBackup.recoveryURL)
                                candidate = try WorkoutBackup.read(from: url)
                            }
                        }
                    }
                } footer: {
                    Text("Review the file before replacing anything. For website exports, use Train → Import site history.")
                }
                if let backup = candidate {
                    Section("Restore preview") {
                        LabeledContent("Saved", value: backup.created.formatted())
                        LabeledContent("Archived workout templates", value: String(backup.templates.count))
                        LabeledContent("Archived exercise slots", value: String(backup.slots.count))
                        LabeledContent("Starting sets in templates", value: String(backup.slots.reduce(0) {
                            $0 + SessionFactory.startingSets($1.plannedSets)
                        }))
                        LabeledContent("Library exercises", value: String(backup.library.count))
                        LabeledContent("Sessions", value: String(backup.sessions.count))
                        LabeledContent("Recorded sets", value: String(backup.sets.filter { $0.value != nil }.count))
                        Button("Replace current data", role: .destructive) { confirm = true }
                            .accessibilityIdentifier("confirmRestore")
                        Button("Cancel") { candidate = nil }
                    }
                }
            }
            .navigationTitle("Backup & Restore")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: close).accessibilityIdentifier("backupDone")
                }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                          defaultFilename: "Workouts-" + String(Date.now.ISO8601Format().prefix(10))) { result in
                perform { _ = try result.get(); message = "Backup saved." }
                document = nil
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                perform {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    candidate = try WorkoutBackup.read(from: url)
                }
            }
            .confirmationDialog("Replace all local workouts and settings?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Replace data", role: .destructive) {
                    guard let backup = candidate else { return }
                    perform {
                        try backup.restore(context: context, recovery: WorkoutBackup.recoveryURL)
                        GuideAlerts.stop()
                        hasUndo = true
                        message = "Restored \(backup.sessions.count) sessions. Tap Done to return to Train."
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The app will keep one copy of your current data on this phone until the next restore. Apple Health records will stay unchanged.")
            }
        }
    }

    private func perform(_ operation: () throws -> Void) {
        message = ""
        candidate = nil
        do { try operation() }
        catch { message = error.localizedDescription }
    }
}
