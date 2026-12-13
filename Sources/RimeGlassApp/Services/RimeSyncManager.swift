import Foundation
import Observation
import RimeGlassBridge
import os

enum RimeSyncError: Error, LocalizedError {
    case emptySyncDirectory

    var errorDescription: String? {
        switch self {
        case .emptySyncDirectory:
            return "同步目录路径不能为空"
        }
    }
}

@MainActor
@Observable
final class RimeSyncManager {
    private(set) var syncDirectoryPath: String
    private(set) var isSyncing: Bool = false
    private(set) var lastSyncDate: Date?
    private(set) var lastSyncMessage: String?

    @ObservationIgnored private let userDataDir: URL
    @ObservationIgnored private let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "RimeSync")

    init(userDataDir: URL) {
        self.userDataDir = userDataDir
        let installationURL = userDataDir.appendingPathComponent("installation.yaml", isDirectory: false)
        if let existingSyncDir = Self.readSyncDirectory(from: installationURL), !existingSyncDir.isEmpty {
            self.syncDirectoryPath = existingSyncDir
        } else {
            self.syncDirectoryPath = Self.defaultSyncDirectoryPath()
        }
    }

    func updateSyncDirectory(_ path: String) throws {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw RimeSyncError.emptySyncDirectory
        }

        let expandedPath = (trimmed as NSString).expandingTildeInPath
        let targetURL = URL(fileURLWithPath: expandedPath, isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: userDataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: targetURL, withIntermediateDirectories: true)

        let escaped = expandedPath
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let syncDirLine = "sync_dir: \"\(escaped)\""

        let installationURL = userDataDir.appendingPathComponent("installation.yaml", isDirectory: false)
        let updatedContent: String
        if let existing = try? String(contentsOf: installationURL, encoding: .utf8) {
            var lines = existing.components(separatedBy: "\n")
            if lines.last == "" {
                lines.removeLast()
            }
            if let idx = lines.firstIndex(where: { Self.isTopLevelKey("sync_dir", line: $0) }) {
                lines[idx] = syncDirLine
            } else {
                lines.append(syncDirLine)
            }
            updatedContent = lines.joined(separator: "\n") + "\n"
        } else {
            let installID = UUID().uuidString.lowercased()
            updatedContent = """
            installation_id: "\(installID)"
            \(syncDirLine)
            """ + "\n"
        }

        try updatedContent.write(to: installationURL, atomically: true, encoding: .utf8)
        syncDirectoryPath = expandedPath
        logger.info("Updated installation.yaml sync_dir to \(expandedPath)")
    }

    func syncNow() {
        guard !isSyncing else { return }

        isSyncing = true
        lastSyncMessage = "正在同步用户词库…"

        do {
            try updateSyncDirectory(syncDirectoryPath)
        } catch {
            isSyncing = false
            lastSyncMessage = "同步目录不可用：\(error.localizedDescription)"
            logger.error("Sync aborted before start: \(error.localizedDescription)")
            NotificationCenter.default.post(
                name: .rimeGlassStatusHUD,
                object: nil,
                userInfo: [
                    "badge": "!",
                    "message": "词库同步失败"
                ]
            )
            return
        }

        RimeEngine.shared.syncUserDataAsync { [weak self] success in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSyncing = false
                if success {
                    self.lastSyncDate = Date()
                    self.lastSyncMessage = "同步完成"
                    NotificationCenter.default.post(
                        name: .rimeGlassStatusHUD,
                        object: nil,
                        userInfo: [
                            "badge": "✓",
                            "message": "词库同步完成"
                        ]
                    )
                } else {
                    self.lastSyncMessage = "同步失败，请检查同步目录"
                    NotificationCenter.default.post(
                        name: .rimeGlassStatusHUD,
                        object: nil,
                        userInfo: [
                            "badge": "!",
                            "message": "词库同步失败"
                        ]
                    )
                }
            }
        }
    }

    private static func defaultSyncDirectoryPath() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let icloudDocs = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        if FileManager.default.fileExists(atPath: icloudDocs.path) {
            return icloudDocs.appendingPathComponent("RimeSync", isDirectory: true).path
        }
        return home.appendingPathComponent("Documents/RimeGlassSync", isDirectory: true).path
    }

    private static func isTopLevelKey(_ key: String, line: String) -> Bool {
        guard let first = line.first, !first.isWhitespace, first != "#" else {
            return false
        }
        return line.hasPrefix("\(key):")
    }

    private static func readSyncDirectory(from installationURL: URL) -> String? {
        guard let content = try? String(contentsOf: installationURL, encoding: .utf8) else {
            return nil
        }
        for rawLine in content.components(separatedBy: .newlines) {
            guard isTopLevelKey("sync_dir", line: rawLine) else { continue }
            let rawValue = String(rawLine.dropFirst("sync_dir:".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawValue.isEmpty else { return nil }
            return unquoteYamlScalar(rawValue)
        }
        return nil
    }

    private static func unquoteYamlScalar(_ value: String) -> String {
        if value.hasPrefix("\""), let endQuote = findClosingDoubleQuote(in: value) {
            let inner = String(value[value.index(after: value.startIndex)..<endQuote])
            return inner
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if value.hasPrefix("'") {
            let start = value.index(after: value.startIndex)
            if let endQuote = value[start...].firstIndex(of: "'") {
                return String(value[start..<endQuote]).replacingOccurrences(of: "''", with: "'")
            }
        }
        if let commentRange = value.range(of: " #") {
            return String(value[..<commentRange.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return value
    }

    private static func findClosingDoubleQuote(in value: String) -> String.Index? {
        var escaped = false
        var idx = value.index(after: value.startIndex)
        while idx < value.endIndex {
            let ch = value[idx]
            if escaped {
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "\"" {
                return idx
            }
            idx = value.index(after: idx)
        }
        return nil
    }
}
