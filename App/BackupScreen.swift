import SwiftUI
import UniformTypeIdentifiers

struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else { throw BackupError.invalidFile }
        guard contents.count <= ProfileBackup.maximumBytes else { throw BackupError.tooLarge }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    static func read(_ url: URL) throws -> ProfileBackup {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let chunk = try handle.read(upToCount: 256 * 1024), !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= ProfileBackup.maximumBytes else { throw BackupError.tooLarge }
        }
        return try ProfileBackup.decode(data)
    }
}

struct BackupScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var reading = false
    @State private var backup: ProfileBackup?
    @State private var confirmingDelete = false
    @State private var notice: String?

    var body: some View {
        List {
            AutoBackupSection(model: model)
            Section {
                Button("Export backup", systemImage: "square.and.arrow.up") {
                    if let data = model.exportBackup() {
                        document = BackupDocument(data: data)
                        exporting = true
                    }
                }
                Button("Restore from backup", systemImage: "square.and.arrow.down") { importing = true }
                    .disabled(reading)
                if reading { ProgressView("Validating backup") }
                if let notice { Text(notice).foregroundStyle(.secondary) }
            } footer: {
                Text("Backup files contain your personal task and study data. Save them somewhere you trust. Running timers are left out.")
            }
            Section {
                Button(role: .destructive) {
                    confirmingDelete = true
                } label: {
                    Label("Delete all SoloQuest data", systemImage: "trash")
                }
            } footer: {
                Text("SoloQuest removes data stored on this device. Backup files you saved in Files remain there.")
            }
        }
        .navigationTitle("Backup and restore")
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "SoloQuest-\(QuestDay().widgetKey).json") { result in
            switch result {
            case .success: notice = "Backup exported."
            case .failure: model.problem = "The backup could not be saved."
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): read(url)
            case .failure: model.problem = "The backup could not be opened."
            }
        }
        .confirmationDialog("Replace current SoloQuest data?", isPresented: Binding(
            get: { backup != nil }, set: { if !$0 { backup = nil } }
        ), titleVisibility: .visible, presenting: backup) { selected in
            Button("Replace with backup", role: .destructive) {
                if model.restoreBackup(selected) { notice = "Backup restored." }
            }
        } message: { selected in
            let quests = selected.profile.questBook.quests.count
            let sessions = selected.profile.study.sessions.count
            Text("\(selected.profile.displayName) · \(quests) tasks · \(sessions) study sessions. Export your current data first if you want to keep it.")
        }
        .alert("Permanently delete SoloQuest data?", isPresented: $confirmingDelete) {
            Button("Delete all data", role: .destructive) {
                if model.deleteAllData() { notice = "Local data deleted." }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes tasks, study history, character progress, and settings from this device.")
        }
    }

    private func read(_ url: URL) {
        reading = true
        Task {
            defer { reading = false }
            do {
                backup = try await Task.detached(priority: .userInitiated) {
                    try BackupDocument.read(url)
                }.value
            } catch {
                model.problem = (error as? BackupError)?.errorDescription ?? "The backup could not be opened."
            }
        }
    }
}
