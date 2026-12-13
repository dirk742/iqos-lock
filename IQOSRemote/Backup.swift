//  Backup.swift
//  Keeps the statistics safe. A copy is kept in the iPhone keychain, which iOS
//  normally keeps when an app is deleted, and can be saved to / restored from a file.

import Foundation
import Security
import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

struct BackupData: Codable {
    var version = 1
    var sticks: [Double] = []
    var lockMinutes: Int?
    var growDaily: Bool?
    var growMax: Int?
    var growStart: Date?
    var lastStickCount: Int?
    var baseline: Int?
    var packPrice: Double?
    var jokers: Int?
    var jokerCheckedDay: Date?

    /// Union of two logs. The same moment can hold several sticks, so keep the highest count per moment.
    static func merge(_ a: [Double], _ b: [Double]) -> [Double] {
        func tally(_ x: [Double]) -> [Int: Int] { x.reduce(into: [:]) { $0[Int(($1 * 1000).rounded()), default: 0] += 1 } }
        return tally(a).merging(tally(b), uniquingKeysWith: max)
            .flatMap { Array(repeating: Double($0.key) / 1000, count: $0.value) }
            .sorted()
    }
}

enum KeychainBackup {
    enum ReadResult { case found(BackupData), none, failed(OSStatus) }

    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "iqoslock.backup",
        kSecAttrAccount as String: "stats",
    ]

    static func read() -> ReadResult {
        var q = query
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return .none }
        guard status == errSecSuccess, let data = out as? Data,
              let b = try? JSONDecoder().decode(BackupData.self, from: data) else { return .failed(status) }
        return .found(b)
    }

    static func write(_ b: BackupData) -> OSStatus {
        guard let data = try? JSONEncoder().encode(b) else { return errSecParam }
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(q as CFDictionary, nil)
    }

    /// Fresh install: put the saved data back before the app reads its settings.
    static func restoreIfFreshInstall() {
        let d = UserDefaults.standard
        guard d.object(forKey: "stickLog") == nil, d.object(forKey: "growStart") == nil,
              case .found(let b) = read() else { return }
        d.set(b.sticks.map { Date(timeIntervalSince1970: $0) }, forKey: "stickLog")
        func put(_ v: Any?, _ key: String) { if let v { d.set(v, forKey: key) } }
        put(b.lockMinutes, "lockMinutes")
        put(b.growDaily, "growDaily")
        put(b.growMax, "growMax")
        put(b.growStart, "growStart")
        put(b.lastStickCount, "lastStickCount")
        put(b.baseline, "baseline")
        put(b.packPrice, "packPrice")
        put(b.jokers, "jokers")
        put(b.jokerCheckedDay, "jokerCheckedDay")
    }
}

extension IQOSManager {
    var savings: SavingsData {
        SavingsData(sticks: stickLog.map(\.timeIntervalSince1970), baseline: baseline, packPrice: packPrice, jokers: jokers)
    }

    var backupData: BackupData {
        BackupData(sticks: stickLog.map(\.timeIntervalSince1970), lockMinutes: lockMinutes, growDaily: growDaily,
                   growMax: growMax, growStart: growStart, lastStickCount: lastStickCount, baseline: baseline,
                   packPrice: packPrice, jokers: jokers, jokerCheckedDay: jokerCheckedDay)
    }

    /// Saves the widget data and the keychain copy. Never replaces a copy with a smaller log.
    func persistStats() {
        switch KeychainBackup.read() {
        case .failed(let s):
            backupOK = false
            info("Backup: could not read the saved copy (\(s))")
        case .found(let old):
            mergeSticks(old.sticks)
            writeBackup()
        case .none:
            writeBackup()
        }
        widgetOK = SharedStore.save(savings)
        if widgetOK { WidgetCenter.shared.reloadTimelines(ofKind: "SavingsWidget") }
    }

    private func writeBackup() {
        let status = KeychainBackup.write(backupData)
        backupOK = status == errSecSuccess
        if !backupOK { info("Backup: could not save (\(status))") }
    }

    /// Adds sticks that are missing from the log; returns how many were added.
    @discardableResult
    func mergeSticks(_ other: [Double]) -> Int {
        let merged = BackupData.merge(stickLog.map(\.timeIntervalSince1970), other)
        let added = merged.count - stickLog.count
        if added > 0 { stickLog = merged.map { Date(timeIntervalSince1970: $0) } }
        return added
    }

    /// Restore from a file: only adds missing sticks, settings stay as they are.
    func restore(from url: URL) -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let b = try? JSONDecoder().decode(BackupData.self, from: data) else {
            return "This file is not an IQOS Lock backup."
        }
        let added = mergeSticks(b.sticks)
        persistStats()
        scheduleDailySummary()
        return "Restored: \(added) stick\(added == 1 ? "" : "s") added."
    }
}

struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(_ b: BackupData) { data = (try? JSONEncoder().encode(b)) ?? Data() }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BackupSection: View {
    @Environment(IQOSManager.self) private var m
    @State private var exporting = false
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        Section {
            StatRow(icon: "checkmark.shield", title: "Automatic copy", value: m.backupOK ? "OK" : "Not working")
            StatRow(icon: "square.grid.2x2", title: "Home-screen widget", value: m.widgetOK ? "OK" : "Not available")
            Button("Save statistics to a file") { exporting = true }
                .fileExporter(isPresented: $exporting, document: BackupFile(m.backupData),
                              contentType: .json, defaultFilename: "IQOS-Lock-backup") { result in
                    if case .failure(let e) = result { message = e.localizedDescription } else { message = "Saved." }
                }
            Button("Restore statistics from a file") { importing = true }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                    switch result {
                    case .success(let url): message = m.restore(from: url)
                    case .failure(let e): message = e.localizedDescription
                    }
                }
            if let message { Text(message).foregroundStyle(.secondary) }
        } header: { Text("Backup") }
          footer: { Text("The automatic copy normally survives deleting the app. A file in Files or iCloud Drive is the safest copy.") }
    }
}
