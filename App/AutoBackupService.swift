import SwiftUI
import UniformTypeIdentifiers

/// Runs scheduled backups to the app's Documents folder and, when chosen, a folder outside the app.
@MainActor
enum AutoBackupService {
    private static let defaults = UserDefaults.standard
    private static let frequencyKey = "backup.frequency"
    private static let lastKey = "backup.last"
    private static let bookmarkKey = "backup.folder"
    private static let folderNameKey = "backup.folderName"
    private static let errorKey = "backup.error"

    static var frequency: BackupFrequency {
        get { BackupFrequency(rawValue: defaults.string(forKey: frequencyKey) ?? "") ?? .weekly }
        set { defaults.set(newValue.rawValue, forKey: frequencyKey) }
    }

    static var lastBackup: Date? { defaults.object(forKey: lastKey) as? Date }
    static var folderName: String? { defaults.string(forKey: folderNameKey) }
    static var lastError: String? { defaults.string(forKey: errorKey) }

    /// Files shows this folder under On My iPhone › SoloQuest › Backups.
    static var appFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appending(path: "Backups", directoryHint: .isDirectory)
    }

    /// Backs up when the schedule says so. Failures are recorded quietly and never interrupt the app.
    static func runIfDue(_ model: ProfileModel, now: Date = .now) {
        guard model.profile.onboardingComplete,
              AutoBackup.isDue(last: lastBackup, now: now, frequency: frequency) else { return }
        run(model, now: now)
    }

    @discardableResult
    static func run(_ model: ProfileModel, now: Date = .now) -> Bool {
        let profile = model.profile
        var problems: [String] = []
        do {
            try AutoBackup.write(profile, to: appFolder, now: now)
        } catch {
            problems.append("The app folder backup failed.")
        }
        if let folder = resolveFolder() {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            do {
                try AutoBackup.write(profile, to: folder, now: now)
            } catch {
                problems.append("SoloQuest couldn’t save to \(folderName ?? "your folder"). Choose the folder again.")
            }
        }
        if problems.isEmpty {
            defaults.set(now, forKey: lastKey)
            defaults.removeObject(forKey: errorKey)
        } else {
            defaults.set(problems.joined(separator: " "), forKey: errorKey)
        }
        return problems.isEmpty
    }

    static func chooseFolder(_ url: URL) -> Bool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData() else { return false }
        defaults.set(bookmark, forKey: bookmarkKey)
        defaults.set(url.lastPathComponent, forKey: folderNameKey)
        return true
    }

    static func forgetFolder() {
        defaults.removeObject(forKey: bookmarkKey)
        defaults.removeObject(forKey: folderNameKey)
    }

    private static func resolveFolder() -> URL? {
        guard let bookmark = defaults.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData() { defaults.set(fresh, forKey: bookmarkKey) }
        return url
    }
}

struct AutoBackupSection: View {
    @ObservedObject var model: ProfileModel
    @State private var frequency = AutoBackupService.frequency
    @State private var choosing = false
    @State private var refresh = 0
    @State private var notice: String?

    var body: some View {
        let _ = refresh
        Section {
            Picker("Automatic backups", selection: $frequency) {
                ForEach(BackupFrequency.allCases) { Text($0.title).tag($0) }
            }
            .onChange(of: frequency) { _, value in AutoBackupService.frequency = value }
            if let last = AutoBackupService.lastBackup {
                LabeledContent("Last backup") { Text(last, format: .dateTime.month().day().hour().minute()) }
            }
            if let name = AutoBackupService.folderName {
                LabeledContent("Extra copy in", value: name)
                Button("Stop saving to \(name)", role: .destructive) {
                    AutoBackupService.forgetFolder()
                    refresh += 1
                }
            } else {
                Button("Also save to a folder", systemImage: "folder.badge.plus") { choosing = true }
            }
            Button("Back up now", systemImage: "arrow.clockwise.icloud") {
                notice = AutoBackupService.run(model) ? "Backup saved." : nil
                refresh += 1
            }
            if let error = AutoBackupService.lastError { Text(error).font(.footnote).foregroundStyle(.red) }
            if let notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Automatic backups")
        } footer: {
            Text("Backups run when you open SoloQuest and keep the newest \(AutoBackup.keep). They appear in Files under On My iPhone › SoloQuest › Backups, which is removed if the app is deleted. Choose a folder in iCloud Drive or On My iPhone to keep copies that survive reinstalling.")
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                notice = AutoBackupService.chooseFolder(url) ? nil : "That folder can’t be used for backups."
                if AutoBackupService.folderName != nil { _ = AutoBackupService.run(model) }
                refresh += 1
            }
        }
    }
}
