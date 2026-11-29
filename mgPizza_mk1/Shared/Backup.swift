//
//  Backup.swift
//  mgPizza_mk1
//
//  Datensicherung: Die Datenbank (Teigrezepte, Saucen, Pizzen, Einkaufsliste) und alle Einstellungen
//  (Anlässe, Gästelisten, Zusatzmengen, Gästeseite …) kommen zusammen in eine Datei.
//  - Automatisch: höchstens einmal am Tag beim Verlassen der App, die letzten 7 liegen in
//    Dateien › Auf meinem iPhone › mgPizza › Sicherungen (und damit auch im iCloud-Backup des iPhones).
//  - Von Hand: „Sicherung erstellen“ → Teilen → „In Dateien sichern“ (z. B. iCloud Drive).
//  Wiederherstellen: Die Datei wird vorgemerkt und beim nächsten App-Start eingespielt, bevor die Datenbank
//  geöffnet wird. Die bisherige Datenbank wird vorher nach „Vor Wiederherstellung“ verschoben.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Inhalt einer Sicherungsdatei (binäre Property List)
nonisolated struct BackupFile: Codable {
    var version = 1
    var created: Date
    var appVersion: String
    /// Dateien der SwiftData-Datenbank: default.store, default.store-wal, default.store-shm
    var files: [String: Data]
    /// Einstellungen der App (UserDefaults), als binäre Property List
    var settings: Data
}

enum BackupError: LocalizedError {
    case noStore, invalidFile

    var errorDescription: String? {
        switch self {
        case .noStore: String(localized: "The database file was not found.")
        case .invalidFile: String(localized: "This file is not an mgPizza backup.")
        }
    }
}

enum Backup {
    struct Entry: Hashable {
        var url: URL
        var date: Date
        var size: Int
    }

    static let fileExtension = "mgpizza"
    private static let storeName = "default.store"
    private static let storeSuffixes = ["", "-wal", "-shm"]
    private static let autoKey = "backupAutoEnabled"
    private static let lastAutoKey = "backupLastAuto"
    private static let keepCount = 7
    /// Nicht mitsichern: gehören zum Gerät bzw. zur Sicherung selbst
    private static let excludedKeys: Set<String> = ["ovenMonitorActive", "ovenHubID", lastAutoKey]

    /// Wann beim letzten Start eine Sicherung eingespielt wurde (für den Hinweis in den Einstellungen)
    static var restoredFrom: Date?
    /// Fehler beim Einspielen beim letzten Start
    static var restoreError: String?

    private static var supportDirectory: URL { URL.applicationSupportDirectory }
    private static func storeFile(_ suffix: String, in folder: URL = URL.applicationSupportDirectory) -> URL {
        folder.appending(path: storeName + suffix)
    }
    private static var pendingURL: URL { supportDirectory.appending(path: "PendingRestore.\(fileExtension)") }
    static var beforeRestoreFolder: URL { supportDirectory.appending(path: "BeforeRestore", directoryHint: .isDirectory) }
    /// Sichtbar in der Dateien-App (UIFileSharingEnabled in der Info.plist)
    static var autoFolder: URL { URL.documentsDirectory.appending(path: "Sicherungen", directoryHint: .isDirectory) }

    static var isAutoEnabled: Bool {
        get { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: autoKey) }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    // MARK: Erstellen

    static func makeData() throws -> Data {
        var files: [String: Data] = [:]
        for suffix in storeSuffixes {
            if let data = try? Data(contentsOf: storeFile(suffix)) { files[storeName + suffix] = data }
        }
        guard files[storeName] != nil else { throw BackupError.noStore }
        let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        let settings = try PropertyListSerialization.data(fromPropertyList: domain.filter { !excludedKeys.contains($0.key) },
                                                          format: .binary, options: 0)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(BackupFile(created: .now, appVersion: appVersion, files: files, settings: settings))
    }

    private static func fileName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmm"
        let stamp = formatter.string(from: date)
        return "mgPizza-Sicherung \(stamp).\(fileExtension)"
    }

    /// Sicherung als Datei im temporären Ordner (zum Teilen / „In Dateien sichern“)
    static func exportFile() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: fileName(.now))
        try makeData().write(to: url, options: .atomic)
        return url
    }

    /// Automatische Sicherung, höchstens einmal in 24 Stunden; behält die letzten 7
    static func autoBackupIfDue() {
        guard isAutoEnabled else { return }
        if let last = UserDefaults.standard.object(forKey: lastAutoKey) as? Date, Date().timeIntervalSince(last) < 24 * 3600 { return }
        do {
            try FileManager.default.createDirectory(at: autoFolder, withIntermediateDirectories: true)
            try makeData().write(to: autoFolder.appending(path: fileName(.now)), options: .atomic)
            UserDefaults.standard.set(Date(), forKey: lastAutoKey)
            for old in autoBackups().dropFirst(keepCount) { try? FileManager.default.removeItem(at: old.url) }
        } catch {
            print("Automatic backup failed: \(error.localizedDescription)")
        }
    }

    /// Automatische Sicherungen, neueste zuerst
    static func autoBackups() -> [Entry] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: autoFolder, includingPropertiesForKeys: keys)) ?? []
        return urls.filter { $0.pathExtension == fileExtension }.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            return Entry(url: url, date: values?.contentModificationDate ?? .distantPast, size: values?.fileSize ?? 0)
        }
        .sorted { $0.date > $1.date }
    }

    // MARK: Wiederherstellen

    /// Datei prüfen und für den nächsten Start vormerken
    static func stageRestore(from url: URL) throws -> BackupFile {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let file = try? PropertyListDecoder().decode(BackupFile.self, from: data), file.files[storeName] != nil
        else { throw BackupError.invalidFile }
        try data.write(to: pendingURL, options: .atomic)
        return file
    }

    static var hasPendingRestore: Bool { FileManager.default.fileExists(atPath: pendingURL.path(percentEncoded: false)) }

    static func cancelPendingRestore() { try? FileManager.default.removeItem(at: pendingURL) }

    /// Beim App-Start, BEVOR die Datenbank geöffnet wird (mgPizza_mk1App.sharedModelContainer)
    static func applyPendingRestore() {
        guard hasPendingRestore else { return }
        let fm = FileManager.default
        defer { try? fm.removeItem(at: pendingURL) }
        guard let data = try? Data(contentsOf: pendingURL),
              let file = try? PropertyListDecoder().decode(BackupFile.self, from: data),
              let store = file.files[storeName] else {
            restoreError = BackupError.invalidFile.localizedDescription
            return
        }
        // Bisherige Datenbank aufheben (nur die letzte)
        try? fm.removeItem(at: beforeRestoreFolder)
        try? fm.createDirectory(at: beforeRestoreFolder, withIntermediateDirectories: true)
        for suffix in storeSuffixes where fm.fileExists(atPath: storeFile(suffix).path(percentEncoded: false)) {
            try? fm.moveItem(at: storeFile(suffix), to: storeFile(suffix, in: beforeRestoreFolder))
        }
        do {
            try store.write(to: storeFile(""), options: .atomic)
            for suffix in storeSuffixes.dropFirst() {
                if let part = file.files[storeName + suffix] { try part.write(to: storeFile(suffix), options: .atomic) }
            }
        } catch {
            restoreError = error.localizedDescription
            // Alte Datenbank zurücklegen
            for suffix in storeSuffixes {
                try? fm.removeItem(at: storeFile(suffix))
                try? fm.moveItem(at: storeFile(suffix, in: beforeRestoreFolder), to: storeFile(suffix))
            }
            return
        }
        if let settings = try? PropertyListSerialization.propertyList(from: file.settings, format: nil) as? [String: Any] {
            for (key, value) in settings where !excludedKeys.contains(key) {
                UserDefaults.standard.set(value, forKey: key)
            }
        }
        restoredFrom = file.created
    }
}

/// Einstellungen › Datensicherung
struct BackupView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var autoEnabled = Backup.isAutoEnabled
    @State private var backups = Backup.autoBackups()
    @State private var exportURL: URL?
    @State private var isImporting = false
    @State private var pending: BackupFile?
    @State private var hasPending = Backup.hasPendingRestore
    @State private var confirmURL: URL?
    @State private var message: String?

    var body: some View {
        List {
            if let restored = Backup.restoredFrom {
                Section {
                    Label("Backup from \(restored.formatted(date: .abbreviated, time: .shortened)) was restored.",
                          systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
            if let error = Backup.restoreError {
                Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
            }
            if hasPending {
                Section {
                    Label("Restore is ready. Close the app completely (swipe it away) and open it again.",
                          systemImage: "arrow.clockwise.circle.fill").foregroundStyle(.orange)
                    Button("Cancel restore", role: .destructive) {
                        Backup.cancelPendingRestore()
                        hasPending = false
                        pending = nil
                    }
                }
            }

            Section {
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("Share or save backup …", systemImage: "square.and.arrow.up")
                    }
                } else {
                    Button("Create backup", systemImage: "externaldrive.badge.plus") { createBackup() }
                }
            } header: {
                Text("Backup now")
            } footer: {
                Text("Contains dough and sauce recipes, pizzas, shopping list, events, guest lists and settings. Choose “Save to Files” → iCloud Drive to keep it off the iPhone.")
            }

            Section {
                Toggle("Daily automatic backup", isOn: $autoEnabled)
                ForEach(backups, id: \.self) { backup in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(backup.date, format: .dateTime.weekday().day().month().hour().minute())
                            Text(Int64(backup.size).formatted(.byteCount(style: .file))).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ShareLink(item: backup.url) { Image(systemName: "square.and.arrow.up") }
                            .buttonStyle(.borderless)
                    }
                    .swipeActions {
                        Button("Restore", systemImage: "arrow.counterclockwise") { confirmURL = backup.url }.tint(.orange)
                    }
                }
            } header: {
                Text("Automatic")
            } footer: {
                Text("Once a day when you leave the app; the last 7 are kept in Files › On My iPhone › mgPizza › Sicherungen and are part of your iPhone's iCloud backup. Swipe left to restore one.")
            }

            Section {
                Button("Restore from file …", systemImage: "folder") { isImporting = true }
            } footer: {
                Text("Replaces all recipes, pizzas, events and settings with the backup. The current data is kept once as a copy inside the app.")
            }
        }
        .navigationTitle("Backup")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: autoEnabled) { _, on in
            Backup.isAutoEnabled = on
            if on { Backup.autoBackupIfDue(); backups = Backup.autoBackups() }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.data, .item]) { result in
            // Kurz warten, bis die Dateiauswahl zu ist, sonst erscheint die Rückfrage nicht
            if case .success(let url) = result {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { confirmURL = url }
            }
        }
        .confirmationDialog("Restore this backup?", isPresented: Binding { confirmURL != nil } set: { if !$0 { confirmURL = nil } },
                            titleVisibility: .visible) {
            Button("Restore", role: .destructive) {
                if let url = confirmURL { stage(url) }
            }
        } message: {
            Text("All current recipes, pizzas, events and settings will be replaced after the app is restarted.")
        }
        .alert("Backup", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {
            Button("OK") {}
        } message: {
            Text(message ?? "")
        }
    }

    private func createBackup() {
        try? modelContext.save()
        do {
            exportURL = try Backup.exportFile()
        } catch {
            message = error.localizedDescription
        }
    }

    private func stage(_ url: URL) {
        do {
            pending = try Backup.stageRestore(from: url)
            hasPending = true
            if let pending {
                message = String(localized: "Backup from \(pending.created.formatted(date: .abbreviated, time: .shortened)) (app \(pending.appVersion)) is ready. Close the app completely and open it again to restore it.")
            }
        } catch {
            message = error.localizedDescription
        }
        confirmURL = nil
    }
}
