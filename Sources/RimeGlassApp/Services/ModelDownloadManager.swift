import CryptoKit
import Foundation
import Observation
import RimeGlassBridge
import RimeGlassCore
import os

private enum ModelDownloadError: Error, LocalizedError {
    case invalidURL(String)
    case httpError(Int)
    case sha256Mismatch(expected: String, actual: String)
    case missingDownloadedFile

    var errorDescription: String? {
        switch self {
        case .invalidURL(let urlString):
            return "无效的下载地址：\(urlString)"
        case .httpError(let statusCode):
            return "下载失败（HTTP \(statusCode)）"
        case .sha256Mismatch(let expected, let actual):
            return "SHA-256 校验失败（预期 \(expected.prefix(12))…，实际 \(actual.prefix(12))…）"
        case .missingDownloadedFile:
            return "下载文件未能保存至临时路径"
        }
    }
}

private final class ModelDownloadSessionDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private let stagedURL: URL
    private let fallbackSizeBytes: Int64
    private let onProgress: @Sendable (Double) -> Void
    private var lastReportedProgress: Double = -1

    init(
        stagedURL: URL,
        fallbackSizeBytes: Int64,
        continuation: CheckedContinuation<URL, Error>,
        onProgress: @escaping @Sendable (Double) -> Void
    ) {
        self.stagedURL = stagedURL
        self.fallbackSizeBytes = fallbackSizeBytes
        self.continuation = continuation
        self.onProgress = onProgress
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : fallbackSizeBytes
        guard expected > 0 else { return }
        let progress = min(0.99, max(0.0, Double(totalBytesWritten) / Double(expected)))

        let shouldEmit: Bool = lock.withLock {
            if lastReportedProgress < 0 || progress - lastReportedProgress >= 0.01 {
                lastReportedProgress = progress
                return true
            }
            return false
        }

        if shouldEmit {
            onProgress(progress)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let httpResponse = downloadTask.response as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            finish(with: .failure(ModelDownloadError.httpStatus(httpResponse.statusCode)))
            return
        }

        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: stagedURL.path) {
                try fm.removeItem(at: stagedURL)
            }
            try fm.moveItem(at: location, to: stagedURL)
            finish(with: .success(stagedURL))
        } catch {
            finish(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(with: .failure(error))
        } else {
            finish(with: .failure(ModelDownloadError.missingDownloadedFile))
        }
    }

    private func finish(with result: Result<URL, Error>) {
        let taken: CheckedContinuation<URL, Error>? = lock.withLock {
            let cont = continuation
            continuation = nil
            return cont
        }
        taken?.resume(with: result)
    }
}

private extension ModelDownloadError {
    static func httpStatus(_ code: Int) -> ModelDownloadError {
        .httpError(code)
    }
}

@MainActor
@Observable
final class ModelDownloadManager {
    enum ModelInstallState: Equatable, Sendable {
        case notInstalled
        case downloading(progress: Double)
        case installed(enabled: Bool)
        case failed(String)
    }

    private(set) var models: [DownloadableModel] = []
    private(set) var states: [String: ModelInstallState] = [:]

    @ObservationIgnored private let userDataDir: URL
    @ObservationIgnored private let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "ModelDownload")
    @ObservationIgnored private var downloadTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var downloadTokens: [String: UUID] = [:]
    @ObservationIgnored private var enabledModelIDs: Set<String> = []

    init(userDataDir: URL, manifestURL: URL? = nil) {
        self.userDataDir = userDataDir
        self.models = Self.loadManifest(from: manifestURL)
        refreshInstalledStates()
    }

    func refreshInstalledStates() {
        let fm = FileManager.default
        let yamlContent = (try? String(contentsOf: rimeIceCustomYamlURL, encoding: .utf8)) ?? ""

        var refreshedEnabled: Set<String> = []
        for model in models {
            let fileURL = userDataDir.appendingPathComponent(model.filename, isDirectory: false)
            let isInstalled = fm.fileExists(atPath: fileURL.path)

            if downloadTasks[model.id] != nil {
                if isModelEnabledInYaml(model, yaml: yamlContent) {
                    refreshedEnabled.insert(model.id)
                }
                continue
            }

            if isInstalled {
                let enabled = isModelEnabledInYaml(model, yaml: yamlContent)
                if enabled {
                    refreshedEnabled.insert(model.id)
                }
                states[model.id] = .installed(enabled: enabled)
            } else {
                states[model.id] = .notInstalled
            }
        }
        enabledModelIDs = refreshedEnabled
    }

    func downloadAndInstall(_ model: DownloadableModel) {
        guard downloadTasks[model.id] == nil else { return }
        guard let url = URL(string: model.downloadURL) else {
            states[model.id] = .failed("无效下载地址")
            return
        }

        let token = UUID()
        downloadTokens[model.id] = token
        states[model.id] = .downloading(progress: 0)

        let task = Task { [weak self] in
            guard let self else { return }
            let stagedURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("rimeglass-\(model.id)-\(token.uuidString).part")
            defer {
                try? FileManager.default.removeItem(at: stagedURL)
                if self.downloadTokens[model.id] == token {
                    self.downloadTasks[model.id] = nil
                    self.downloadTokens[model.id] = nil
                }
            }

            do {
                let downloadedURL = try await Self.downloadFile(
                    from: url,
                    to: stagedURL,
                    fallbackSizeBytes: model.sizeBytes
                ) { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self, self.downloadTokens[model.id] == token else { return }
                        self.states[model.id] = .downloading(progress: progress)
                    }
                }

                try Task.checkCancellation()
                guard self.downloadTokens[model.id] == token else { return }

                let digest = try await Task.detached(priority: .utility) {
                    try Self.computeSHA256(for: downloadedURL)
                }.value

                try Task.checkCancellation()
                guard self.downloadTokens[model.id] == token else { return }

                let expected = model.sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let isExplicitHexDigest = expected.count == 64 && expected.allSatisfy(\.isHexDigit)
                if isExplicitHexDigest {
                    guard digest == expected else {
                        throw ModelDownloadError.sha256Mismatch(expected: expected, actual: digest)
                    }
                } else {
                    self.logger.info("Downloaded \(model.filename) SHA-256 (\(model.sha256)): \(digest)")
                }

                let fm = FileManager.default
                try fm.createDirectory(at: self.userDataDir, withIntermediateDirectories: true)
                let destinationURL = self.userDataDir.appendingPathComponent(model.filename, isDirectory: false)
                if fm.fileExists(atPath: destinationURL.path) {
                    _ = try fm.replaceItemAt(destinationURL, withItemAt: downloadedURL)
                } else {
                    try fm.moveItem(at: downloadedURL, to: destinationURL)
                }

                self.enabledModelIDs.insert(model.id)
                try self.writeManagedYamlPatch()
                if self.downloadTokens[model.id] == token {
                    self.downloadTasks[model.id] = nil
                    self.downloadTokens[model.id] = nil
                }
                self.refreshInstalledStates()
                RimeEngine.shared.deployWorkspaceAsync()
            } catch is CancellationError {
                if self.downloadTokens[model.id] == token {
                    self.downloadTasks[model.id] = nil
                    self.downloadTokens[model.id] = nil
                    self.refreshInstalledStates()
                }
            } catch {
                self.logger.error("Model download/install failed for \(model.id): \(error.localizedDescription)")
                if self.downloadTokens[model.id] == token {
                    self.downloadTasks[model.id] = nil
                    self.downloadTokens[model.id] = nil
                    self.states[model.id] = .failed(error.localizedDescription)
                }
            }
        }

        downloadTasks[model.id] = task
    }

    func setEnabled(_ enabled: Bool, for model: DownloadableModel) {
        let fileURL = userDataDir.appendingPathComponent(model.filename, isDirectory: false)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            enabledModelIDs.remove(model.id)
            states[model.id] = .notInstalled
            return
        }

        if enabled {
            enabledModelIDs.insert(model.id)
        } else {
            enabledModelIDs.remove(model.id)
        }

        do {
            try writeManagedYamlPatch()
            refreshInstalledStates()
            RimeEngine.shared.deployWorkspaceAsync()
        } catch {
            logger.error("Failed to update rime_ice.custom.yaml for \(model.id): \(error.localizedDescription)")
            states[model.id] = .failed("更新方案补丁失败：\(error.localizedDescription)")
        }
    }

    func remove(_ model: DownloadableModel) {
        downloadTasks[model.id]?.cancel()
        downloadTasks[model.id] = nil
        downloadTokens[model.id] = nil

        let wasEnabled = enabledModelIDs.contains(model.id)
        enabledModelIDs.remove(model.id)

        let fileURL = userDataDir.appendingPathComponent(model.filename, isDirectory: false)
        let hadFile = FileManager.default.fileExists(atPath: fileURL.path)
        if hadFile {
            try? FileManager.default.removeItem(at: fileURL)
        }

        do {
            if hadFile || wasEnabled || FileManager.default.fileExists(atPath: rimeIceCustomYamlURL.path) {
                try writeManagedYamlPatch()
            }
        } catch {
            logger.error("Failed to clean managed patch while removing \(model.id): \(error.localizedDescription)")
        }

        refreshInstalledStates()
        if wasEnabled {
            RimeEngine.shared.deployWorkspaceAsync()
        }
    }

    private var rimeIceCustomYamlURL: URL {
        userDataDir.appendingPathComponent("rime_ice.custom.yaml", isDirectory: false)
    }

    private func writeManagedYamlPatch() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: userDataDir, withIntermediateDirectories: true)

        var managedEntries: [(key: String, yamlValue: String)] = []
        for model in models where enabledModelIDs.contains(model.id) {
            let fileURL = userDataDir.appendingPathComponent(model.filename, isDirectory: false)
            guard fm.fileExists(atPath: fileURL.path) else { continue }

            switch model.kind {
            case .octagram:
                let language = model.filename.hasSuffix(".gram")
                    ? String(model.filename.dropLast(5))
                    : model.filename
                managedEntries.append(("grammar/language", language))
                managedEntries.append(("grammar/collocation_max_length", "5"))
                managedEntries.append(("grammar/collocation_min_length", "2"))
                managedEntries.append(("grammar/collocation_penalty", "-12"))
                managedEntries.append(("grammar/non_collocation_penalty", "-12"))
                managedEntries.append(("grammar/weak_collocation_penalty", "-24"))
                managedEntries.append(("grammar/rear_penalty", "-18"))
                managedEntries.append(("translator/contextual_suggestions", "true"))

            case .predict:
                managedEntries.append(("engine/processors/@before 0", "predictor"))
                managedEntries.append(("engine/translators/@before 0", "predict_translator"))
                managedEntries.append(("predictor/db", model.filename))
                managedEntries.append(("predictor/max_candidates", "5"))
                managedEntries.append(("predictor/max_iterations", "1"))
                managedEntries.append(("switches/@next", "{name: prediction, reset: 1, states: [\"关闭预测\", \"开启预测\"]}"))
            }
        }

        let existingYaml = try? String(contentsOf: rimeIceCustomYamlURL, encoding: .utf8)
        let patchedYaml = RimeYamlPatcher.applyManagedPatch(
            existingYaml: existingYaml,
            managedEntries: managedEntries
        )
        try patchedYaml.write(to: rimeIceCustomYamlURL, atomically: true, encoding: .utf8)
    }

    private func isModelEnabledInYaml(_ model: DownloadableModel, yaml: String) -> Bool {
        let activeLines = yaml
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }

        switch model.kind {
        case .octagram:
            let language = model.filename.hasSuffix(".gram")
                ? String(model.filename.dropLast(5))
                : model.filename
            return activeLines.contains { line in
                (line.contains("grammar/language") && line.contains(language))
                    || (line.hasPrefix("language:") && line.contains(language))
            }
        case .predict:
            let hasPredictor = activeLines.contains { $0.contains("predictor") }
            let hasTranslator = activeLines.contains { $0.contains("predict_translator") }
            return hasPredictor && hasTranslator
        }
    }

    private static func loadManifest(from explicitURL: URL?) -> [DownloadableModel] {
        let candidates: [URL?] = [
            explicitURL,
            Bundle.main.url(forResource: "ModelsManifest", withExtension: "json")
        ]

        let decoder = JSONDecoder()
        for candidate in candidates.compactMap({ $0 }) {
            if let data = try? Data(contentsOf: candidate),
               let manifest = try? decoder.decode(ModelManifest.self, from: data),
               !manifest.models.isEmpty {
                return manifest.models
            }
        }

        return [
            DownloadableModel(
                id: "octagram",
                displayName: "八股文中文语法模型 (Octagram)",
                filename: "zh-hans-t-essay-bgw.gram",
                downloadURL: "https://github.com/lotem/rime-octagram-data/raw/hans/zh-hans-t-essay-bgw.gram",
                sha256: "verify-on-download",
                sizeBytes: 50_331_648,
                license: "LGPL-3.0",
                kind: .octagram
            ),
            DownloadableModel(
                id: "predict",
                displayName: "中文词后联想词库 (Predict)",
                filename: "predict.db",
                downloadURL: "https://github.com/kenspc/rime-predict-zh/releases/latest/download/predict.db",
                sha256: "verify-on-download",
                sizeBytes: 12_582_912,
                license: "GPL-3.0",
                kind: .predict
            )
        ]
    }

    private nonisolated static func downloadFile(
        from url: URL,
        to stagedURL: URL,
        fallbackSizeBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        final class TaskHolder: @unchecked Sendable {
            private let lock = NSLock()
            private var task: URLSessionDownloadTask?
            private var cancelled = false

            func set(_ task: URLSessionDownloadTask) {
                let shouldCancel = lock.withLock {
                    self.task = task
                    return self.cancelled
                }
                if shouldCancel {
                    task.cancel()
                }
            }

            func cancel() {
                let target: URLSessionDownloadTask? = lock.withLock {
                    self.cancelled = true
                    return self.task
                }
                target?.cancel()
            }
        }

        let holder = TaskHolder()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let delegate = ModelDownloadSessionDelegate(
                    stagedURL: stagedURL,
                    fallbackSizeBytes: fallbackSizeBytes,
                    continuation: continuation,
                    onProgress: onProgress
                )
                let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
                let downloadTask = session.downloadTask(with: url)
                holder.set(downloadTask)
                downloadTask.resume()
                session.finishTasksAndInvalidate()
            }
        } onCancel: {
            holder.cancel()
        }
    }

    private nonisolated static func computeSHA256(for fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
