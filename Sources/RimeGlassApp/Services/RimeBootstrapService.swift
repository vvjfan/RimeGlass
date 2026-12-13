import Foundation
import os

public enum RimeBootstrapError: Error, LocalizedError, Sendable {
    case squirrelDirectoryNotFound(URL)

    public var errorDescription: String? {
        switch self {
        case .squirrelDirectoryNotFound(let url):
            return "未找到 Squirrel 用户目录：\(url.path)"
        }
    }
}

public enum RimeBootstrapService {
    private static let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "Bootstrap")

    private static let candidateSchemas = [
        "rime_ice",
        "double_pinyin_flypy",
        "double_pinyin_zrm",
        "double_pinyin",
        "double_pinyin_mspy",
        "double_pinyin_abc",
        "double_pinyin_sogou",
        "double_pinyin_ziguang",
        "double_pinyin_jiajia"
    ]

    private static let excludedTopLevelNames: Set<String> = [
        "build",
        "sync",
        "trash",
        "installation.yaml",
        "user.yaml",
        "rime.log",
        ".DS_Store"
    ]

    private static let excludedTopLevelExtensions: Set<String> = [
        "log",
        "bin",
        "old",
        "snapshot",
        "kct"
    ]

    public static func bootstrapIfNeeded(sharedSupportURL: URL, userDataDir: URL) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: userDataDir, withIntermediateDirectories: true)
        } catch {
            logger.error("Failed to create userDataDir \(userDataDir.path): \(error.localizedDescription)")
            return
        }

        let defaultCustomURL = userDataDir.appendingPathComponent("default.custom.yaml", isDirectory: false)
        guard !fm.fileExists(atPath: defaultCustomURL.path) else {
            return
        }

        let availableSchemas = candidateSchemas.filter { schemaId in
            let filename = "\(schemaId).schema.yaml"
            return fm.fileExists(atPath: sharedSupportURL.appendingPathComponent(filename).path)
                || fm.fileExists(atPath: userDataDir.appendingPathComponent(filename).path)
        }

        let enabledSchemas = availableSchemas.isEmpty
            ? ["rime_ice", "double_pinyin_flypy", "double_pinyin", "double_pinyin_mspy"]
            : availableSchemas

        let schemaLines = enabledSchemas.map { "    - schema: \($0)" }.joined(separator: "\n")
        let initialYaml = """
        # RimeGlass initial default customization
        # Safe to edit; RimeGlass never overwrites existing *.custom.yaml files.
        patch:
          schema_list:
        \(schemaLines)
          "menu/page_size": 5
        """ + "\n"

        do {
            try initialYaml.write(to: defaultCustomURL, atomically: true, encoding: .utf8)
            logger.info("Seeded initial default.custom.yaml with \(enabledSchemas.count) schemas.")
        } catch {
            logger.error("Failed to seed default.custom.yaml: \(error.localizedDescription)")
        }
    }

    public static func importFromSquirrel(into userDataDir: URL) throws -> Int {
        let squirrelDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Rime", isDirectory: true)
        return try importFromSquirrel(from: squirrelDir, into: userDataDir)
    }

    public static func importFromSquirrel(from sourceDir: URL, into userDataDir: URL) throws -> Int {
        let fm = FileManager.default
        var isSourceDirectory: ObjCBool = false
        guard fm.fileExists(atPath: sourceDir.path, isDirectory: &isSourceDirectory),
              isSourceDirectory.boolValue else {
            throw RimeBootstrapError.squirrelDirectoryNotFound(sourceDir)
        }

        try fm.createDirectory(at: userDataDir, withIntermediateDirectories: true)

        let entries = try fm.contentsOfDirectory(
            at: sourceDir,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        var copiedCount = 0
        for srcURL in entries {
            let name = srcURL.lastPathComponent
            if excludedTopLevelNames.contains(name) {
                continue
            }

            let values = try srcURL.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            let destURL = userDataDir.appendingPathComponent(name, isDirectory: values.isDirectory == true)

            if values.isDirectory == true {
                if name.hasSuffix(".userdb") {
                    // Never merge two separate LevelDB directories; only copy if destination doesn't exist.
                    guard !fm.fileExists(atPath: destURL.path) else {
                        continue
                    }
                    copiedCount += try copyDirectoryNonConflicting(from: srcURL, to: destURL, skippingNames: ["LOCK", ".DS_Store"])
                } else {
                    copiedCount += try copyDirectoryNonConflicting(from: srcURL, to: destURL, skippingNames: [".DS_Store"])
                }
            } else {
                let ext = srcURL.pathExtension.lowercased()
                if excludedTopLevelExtensions.contains(ext) {
                    continue
                }
                guard !fm.fileExists(atPath: destURL.path) else {
                    continue
                }
                try fm.copyItem(at: srcURL, to: destURL)
                copiedCount += 1
            }
        }

        logger.info("Imported \(copiedCount) files from Squirrel (\(sourceDir.path)) into \(userDataDir.path).")
        return copiedCount
    }

    private static func copyDirectoryNonConflicting(
        from sourceDir: URL,
        to destDir: URL,
        skippingNames: Set<String>
    ) throws -> Int {
        let fm = FileManager.default
        try fm.createDirectory(at: destDir, withIntermediateDirectories: true)

        let children = try fm.contentsOfDirectory(
            at: sourceDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        )

        var count = 0
        for child in children {
            let name = child.lastPathComponent
            if skippingNames.contains(name) {
                continue
            }

            let values = try child.resourceValues(forKeys: [.isDirectoryKey])
            let destChild = destDir.appendingPathComponent(name, isDirectory: values.isDirectory == true)

            if values.isDirectory == true {
                count += try copyDirectoryNonConflicting(from: child, to: destChild, skippingNames: skippingNames)
            } else if !fm.fileExists(atPath: destChild.path) {
                try fm.copyItem(at: child, to: destChild)
                count += 1
            }
        }
        return count
    }
}
