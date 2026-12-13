import Foundation
import Rime
import RimeOpenCCData
import os

public typealias RimeGlassSessionId = UInt

public struct RimeCandidateItem: Sendable, Equatable {
    public let index: Int
    public let text: String
    public let comment: String?

    public init(index: Int, text: String, comment: String?) {
        self.index = index
        self.text = text
        self.comment = comment
    }
}

public struct RimeContextSnapshot: Sendable, Equatable {
    public let preedit: String
    public let caretPosition: Int
    public let pageIndex: Int
    public let pageSize: Int
    public let isLastPage: Bool
    public let highlightedIndexOnPage: Int
    public let candidates: [RimeCandidateItem]

    public init(
        preedit: String,
        caretPosition: Int,
        pageIndex: Int,
        pageSize: Int,
        isLastPage: Bool,
        highlightedIndexOnPage: Int,
        candidates: [RimeCandidateItem]
    ) {
        self.preedit = preedit
        self.caretPosition = caretPosition
        self.pageIndex = pageIndex
        self.pageSize = pageSize
        self.isLastPage = isLastPage
        self.highlightedIndexOnPage = highlightedIndexOnPage
        self.candidates = candidates
    }
}

public struct RimeStatusSnapshot: Sendable, Equatable {
    public let schemaId: String
    public let schemaName: String
    public let isDisabled: Bool
    public let isComposing: Bool
    public let isAsciiMode: Bool
    public let isFullShape: Bool
    public let isSimplified: Bool
    public let isAsciiPunct: Bool

    public init(
        schemaId: String,
        schemaName: String,
        isDisabled: Bool,
        isComposing: Bool,
        isAsciiMode: Bool,
        isFullShape: Bool,
        isSimplified: Bool,
        isAsciiPunct: Bool
    ) {
        self.schemaId = schemaId
        self.schemaName = schemaName
        self.isDisabled = isDisabled
        self.isComposing = isComposing
        self.isAsciiMode = isAsciiMode
        self.isFullShape = isFullShape
        self.isSimplified = isSimplified
        self.isAsciiPunct = isAsciiPunct
    }
}

public struct RimeSchemaInfo: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum RimeNotificationEvent: Sendable, Equatable {
    case deployStarted
    case deploySucceeded
    case deployFailed
    case schemaChanged(String)
    case optionChanged(name: String, enabled: Bool)
}

public enum RimeEngineError: Error, LocalizedError {
    case apiUnavailable
    case failedToCreateDirectories(Error)

    public var errorDescription: String? {
        switch self {
        case .apiUnavailable:
            return "librime C API (rime_get_api) returned nil."
        case .failedToCreateDirectories(let underlying):
            return "Failed to prepare Rime data directories: \(underlying.localizedDescription)"
        }
    }
}

public final class RimeEngine: @unchecked Sendable {
    public static let shared = RimeEngine()

    private static let globalSetupLock = NSLock()
    private nonisolated(unsafe) static var didSetupProcessGlobal = false

    private let lock = NSRecursiveLock()
    private let notificationLock = NSLock()
    private let maintenanceQueue = DispatchQueue(label: "dev.rimeglass.engine.maintenance", qos: .userInitiated)
    private let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "RimeEngine")
    private var api: UnsafeMutablePointer<RimeApi>?
    private var isStarted = false
    private var allocatedCStrings: [UnsafeMutablePointer<CChar>] = []
    private var maintenanceActive = false
    private var _onNotification: (@Sendable (RimeNotificationEvent) -> Void)?
    private var lastMaintenanceResult: Bool?

    public var onNotification: (@Sendable (RimeNotificationEvent) -> Void)? {
        get {
            notificationLock.lock()
            defer { notificationLock.unlock() }
            return _onNotification
        }
        set {
            notificationLock.lock()
            _onNotification = newValue
            notificationLock.unlock()
        }
    }

    public var isMaintenanceRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return maintenanceActive
    }

    public init() {}

    deinit {
        shutdown()
    }

    public func start(sharedDataDir: URL, userDataDir: URL, logDir: URL) throws {
        lock.lock()
        defer { lock.unlock() }

        guard !isStarted else { return }

        guard let rimeApi = rime_get_api() else {
            throw RimeEngineError.apiUnavailable
        }
        self.api = rimeApi

        do {
            let fm = FileManager.default
            if !fm.fileExists(atPath: sharedDataDir.path) {
                try fm.createDirectory(at: sharedDataDir, withIntermediateDirectories: true)
            }
            try fm.createDirectory(at: userDataDir, withIntermediateDirectories: true)
            try fm.createDirectory(at: logDir, withIntermediateDirectories: true)

            let openccDest = sharedDataDir.appendingPathComponent("opencc", isDirectory: true)
            if !fm.fileExists(atPath: openccDest.path) {
                do {
                    try fm.copyItem(at: RimeOpenCCData.url, to: openccDest)
                } catch {
                    let userOpenccDest = userDataDir.appendingPathComponent("opencc", isDirectory: true)
                    if !fm.fileExists(atPath: userOpenccDest.path) {
                        try fm.copyItem(at: RimeOpenCCData.url, to: userOpenccDest)
                    }
                }
            }
        } catch {
            throw RimeEngineError.failedToCreateDirectories(error)
        }

        freeAllocatedCStrings()

        var traits = RimeTraits()
        traits.data_size = Int32(MemoryLayout<RimeTraits>.size - MemoryLayout<Int32>.size)
        traits.shared_data_dir = persistCString(sharedDataDir.path)
        traits.user_data_dir = persistCString(userDataDir.path)
        traits.distribution_name = persistCString("RimeGlass")
        traits.distribution_code_name = persistCString("RimeGlass")
        traits.distribution_version = persistCString("0.1.0")
        traits.app_name = persistCString("rime.rimeglass")
        traits.min_log_level = 1
        traits.log_dir = persistCString(logDir.path)

        Self.globalSetupLock.lock()
        let shouldRunGlobalSetup = !Self.didSetupProcessGlobal
        if shouldRunGlobalSetup {
            Self.didSetupProcessGlobal = true
        }
        Self.globalSetupLock.unlock()

        installNotificationHandler(api: rimeApi)
        if shouldRunGlobalSetup {
            rimeApi.pointee.setup(&traits)
        }
        rimeApi.pointee.initialize(&traits)

        maintenanceActive = true
        _ = rimeApi.pointee.start_maintenance(false)
        rimeApi.pointee.join_maintenance_thread()
        maintenanceActive = false

        isStarted = true
        logger.info("RimeEngine initialized (shared: \(sharedDataDir.path), user: \(userDataDir.path))")
    }

    public func shutdown() {
        lock.lock()
        let apiToJoin = (isStarted && maintenanceActive) ? api : nil
        lock.unlock()

        if let apiToJoin {
            apiToJoin.pointee.join_maintenance_thread()
        }

        lock.lock()
        defer { lock.unlock() }

        guard isStarted, let api else { return }
        api.pointee.join_maintenance_thread()
        api.pointee.set_notification_handler(nil, nil)
        api.pointee.cleanup_all_sessions()
        api.pointee.finalize()
        freeAllocatedCStrings()
        isStarted = false
        maintenanceActive = false
    }

    public func createSession() -> RimeGlassSessionId {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, let api else { return 0 }
        return UInt(api.pointee.create_session())
    }

    public func destroySession(_ sessionId: RimeGlassSessionId) {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return }
        _ = api.pointee.destroy_session(RimeSessionId(sessionId))
    }

    public func findSession(_ sessionId: RimeGlassSessionId) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return false }
        return api.pointee.find_session(RimeSessionId(sessionId))
    }

    public func processKey(sessionId: RimeGlassSessionId, keycode: Int32, modifiers: Int32) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return false }
        return api.pointee.process_key(RimeSessionId(sessionId), keycode, modifiers)
    }

    public func clearComposition(sessionId: RimeGlassSessionId) {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return }
        api.pointee.clear_composition(RimeSessionId(sessionId))
    }

    public func commitComposition(sessionId: RimeGlassSessionId) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return false }
        return api.pointee.commit_composition(RimeSessionId(sessionId))
    }

    public func consumeCommit(sessionId: RimeGlassSessionId) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return nil }

        var commit = RimeCommit()
        commit.data_size = Int32(MemoryLayout<RimeCommit>.size - MemoryLayout<Int32>.size)
        guard api.pointee.get_commit(RimeSessionId(sessionId), &commit) else { return nil }
        defer { _ = api.pointee.free_commit(&commit) }
        guard let textPtr = commit.text else { return nil }
        return String(cString: textPtr)
    }

    public func contextSnapshot(sessionId: RimeGlassSessionId) -> RimeContextSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return nil }

        var ctx = RimeContext()
        ctx.data_size = Int32(MemoryLayout<RimeContext>.size - MemoryLayout<Int32>.size)
        guard api.pointee.get_context(RimeSessionId(sessionId), &ctx) else { return nil }
        defer { _ = api.pointee.free_context(&ctx) }

        let preedit = ctx.composition.preedit.map { String(cString: $0) } ?? ""
        let pageSize = Int(ctx.menu.page_size)
        let pageIndex = Int(ctx.menu.page_no)
        let numCandidates = Int(ctx.menu.num_candidates)

        var candidates: [RimeCandidateItem] = []
        candidates.reserveCapacity(numCandidates)

        if let ptr = ctx.menu.candidates {
            let baseIndex = pageIndex * pageSize
            for i in 0..<numCandidates {
                let c = ptr[i]
                let text = c.text.map { String(cString: $0) } ?? ""
                let comment = c.comment.map { String(cString: $0) }
                candidates.append(RimeCandidateItem(index: baseIndex + i, text: text, comment: comment))
            }
        }

        return RimeContextSnapshot(
            preedit: preedit,
            caretPosition: Int(ctx.composition.cursor_pos),
            pageIndex: pageIndex,
            pageSize: pageSize,
            isLastPage: ctx.menu.is_last_page,
            highlightedIndexOnPage: Int(ctx.menu.highlighted_candidate_index),
            candidates: candidates
        )
    }

    public func statusSnapshot(sessionId: RimeGlassSessionId) -> RimeStatusSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return nil }

        var status = RimeStatus()
        status.data_size = Int32(MemoryLayout<RimeStatus>.size - MemoryLayout<Int32>.size)
        guard api.pointee.get_status(RimeSessionId(sessionId), &status) else { return nil }
        defer { _ = api.pointee.free_status(&status) }

        return RimeStatusSnapshot(
            schemaId: status.schema_id.map { String(cString: $0) } ?? "",
            schemaName: status.schema_name.map { String(cString: $0) } ?? "",
            isDisabled: status.is_disabled,
            isComposing: status.is_composing,
            isAsciiMode: status.is_ascii_mode,
            isFullShape: status.is_full_shape,
            isSimplified: status.is_simplified,
            isAsciiPunct: status.is_ascii_punct
        )
    }

    public func fetchCandidates(sessionId: RimeGlassSessionId, fromIndex: Int, limit: Int) -> [RimeCandidateItem] {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, limit > 0, let api else { return [] }

        var iterator = RimeCandidateListIterator()
        guard api.pointee.candidate_list_from_index(RimeSessionId(sessionId), &iterator, Int32(fromIndex)) else {
            return []
        }
        defer { api.pointee.candidate_list_end(&iterator) }

        var items: [RimeCandidateItem] = []
        items.reserveCapacity(limit)
        while items.count < limit && api.pointee.candidate_list_next(&iterator) {
            let text = iterator.candidate.text.map { String(cString: $0) } ?? ""
            let comment = iterator.candidate.comment.map { String(cString: $0) }
            items.append(RimeCandidateItem(index: Int(iterator.index), text: text, comment: comment))
        }
        return items
    }

    public func selectCandidate(sessionId: RimeGlassSessionId, index: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, index >= 0, let api else { return false }
        return api.pointee.select_candidate(RimeSessionId(sessionId), index)
    }

    public func highlightCandidate(sessionId: RimeGlassSessionId, index: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, index >= 0, let api else { return false }
        return api.pointee.highlight_candidate(RimeSessionId(sessionId), index)
    }

    public func deleteCandidate(sessionId: RimeGlassSessionId, index: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, index >= 0, let api else { return false }
        return api.pointee.delete_candidate(RimeSessionId(sessionId), index)
    }

    public func changePage(sessionId: RimeGlassSessionId, backward: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return false }
        return api.pointee.change_page(RimeSessionId(sessionId), backward)
    }

    public func getOption(sessionId: RimeGlassSessionId, name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return false }
        return name.withCString { api.pointee.get_option(RimeSessionId(sessionId), $0) }
    }

    public func setOption(sessionId: RimeGlassSessionId, name: String, value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return }
        name.withCString { api.pointee.set_option(RimeSessionId(sessionId), $0, value) }
    }

    public func schemaList() -> [RimeSchemaInfo] {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, let api else { return [] }

        var list = RimeSchemaList()
        guard api.pointee.get_schema_list(&list) else { return [] }
        defer { api.pointee.free_schema_list(&list) }

        guard let itemsPtr = list.list, list.size > 0 else { return [] }
        var schemas: [RimeSchemaInfo] = []
        schemas.reserveCapacity(Int(list.size))
        for i in 0..<Int(list.size) {
            let item = itemsPtr[i]
            let id = item.schema_id.map { String(cString: $0) } ?? ""
            guard !id.isEmpty else { continue }
            let rawName = item.name.map { String(cString: $0) } ?? ""
            schemas.append(RimeSchemaInfo(id: id, name: rawName.isEmpty ? id : rawName))
        }
        return schemas
    }

    public func currentSchemaId(sessionId: RimeGlassSessionId) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, let api else { return nil }

        var buffer = [CChar](repeating: 0, count: 256)
        let ok = buffer.withUnsafeMutableBufferPointer { buf -> Bool in
            guard let base = buf.baseAddress, buf.count > 1 else { return false }
            return api.pointee.get_current_schema(RimeSessionId(sessionId), base, buf.count - 1)
        }
        guard ok else { return nil }
        buffer[buffer.count - 1] = 0
        let schemaId = buffer.withUnsafeBufferPointer { ptr -> String in
            guard let base = ptr.baseAddress else { return "" }
            return String(cString: base)
        }
        return schemaId.isEmpty ? nil : schemaId
    }

    public func selectSchema(sessionId: RimeGlassSessionId, schemaId: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, !schemaId.isEmpty, let api else { return false }
        return schemaId.withCString { api.pointee.select_schema(RimeSessionId(sessionId), $0) }
    }

    public func stateLabel(sessionId: RimeGlassSessionId, optionName: String, state: Bool) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard isStarted, !maintenanceActive, sessionId != 0, !optionName.isEmpty, let api else { return nil }
        guard let ptr = optionName.withCString({ api.pointee.get_state_label(RimeSessionId(sessionId), $0, state) }) else {
            return nil
        }
        let label = String(cString: ptr)
        return label.isEmpty ? nil : label
    }

    public func deployWorkspace() -> Bool {
        lock.lock()
        guard isStarted, !maintenanceActive, let api else {
            lock.unlock()
            return false
        }
        maintenanceActive = true
        // Close active sessions & finalize before full maintenance so no open mmap'd *.table.bin handles collide.
        api.pointee.cleanup_all_sessions()
        api.pointee.finalize()
        installNotificationHandler(api: api)
        api.pointee.initialize(nil)
        lock.unlock()

        defer {
            lock.lock()
            maintenanceActive = false
            lock.unlock()
        }

        resetLastMaintenanceResult()
        let started = api.pointee.start_maintenance(true)
        api.pointee.join_maintenance_thread()
        let outcome = consumeLastMaintenanceResult()
        return started && (outcome ?? true)
    }

    public func deployWorkspaceAsync(completion: (@Sendable (Bool) -> Void)? = nil) {
        maintenanceQueue.async { [weak self] in
            let success = self?.deployWorkspace() ?? false
            completion?(success)
        }
    }

    public func syncUserData() -> Bool {
        lock.lock()
        guard isStarted, !maintenanceActive, let api else {
            lock.unlock()
            return false
        }
        maintenanceActive = true
        lock.unlock()

        defer {
            lock.lock()
            maintenanceActive = false
            lock.unlock()
        }

        resetLastMaintenanceResult()
        let started = api.pointee.sync_user_data()
        api.pointee.join_maintenance_thread()
        let outcome = consumeLastMaintenanceResult()
        return started && (outcome ?? true)
    }

    public func syncUserDataAsync(completion: (@Sendable (Bool) -> Void)? = nil) {
        maintenanceQueue.async { [weak self] in
            let success = self?.syncUserData() ?? false
            completion?(success)
        }
    }

    private func installNotificationHandler(api: UnsafeMutablePointer<RimeApi>) {
        api.pointee.set_notification_handler({ contextObject, _, messageTypePtr, messageValuePtr in
            guard let contextObject,
                  let messageTypePtr,
                  let messageValuePtr else { return }
            let engine = Unmanaged<RimeEngine>.fromOpaque(contextObject).takeUnretainedValue()
            let messageType = String(cString: messageTypePtr)
            let messageValue = String(cString: messageValuePtr)
            engine.handleCNotification(type: messageType, value: messageValue)
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    private func handleCNotification(type: String, value: String) {
        let event: RimeNotificationEvent?
        switch type {
        case "deploy":
            switch value {
            case "start":
                event = .deployStarted
            case "success":
                setLastMaintenanceResult(true)
                event = .deploySucceeded
            case "failure":
                setLastMaintenanceResult(false)
                event = .deployFailed
            default:
                event = nil
            }
        case "schema":
            let schemaId = value.split(separator: "/", maxSplits: 1).first.map(String.init) ?? value
            event = schemaId.isEmpty ? nil : .schemaChanged(schemaId)
        case "option":
            if value.hasPrefix("!") {
                let optionName = String(value.dropFirst())
                event = optionName.isEmpty ? nil : .optionChanged(name: optionName, enabled: false)
            } else {
                event = value.isEmpty ? nil : .optionChanged(name: value, enabled: true)
            }
        default:
            event = nil
        }

        guard let event else { return }
        let handler = currentNotificationHandler()
        handler?(event)
    }

    private func currentNotificationHandler() -> (@Sendable (RimeNotificationEvent) -> Void)? {
        notificationLock.lock()
        defer { notificationLock.unlock() }
        return _onNotification
    }

    private func resetLastMaintenanceResult() {
        notificationLock.lock()
        lastMaintenanceResult = nil
        notificationLock.unlock()
    }

    private func setLastMaintenanceResult(_ success: Bool) {
        notificationLock.lock()
        lastMaintenanceResult = success
        notificationLock.unlock()
    }

    private func consumeLastMaintenanceResult() -> Bool? {
        notificationLock.lock()
        defer { notificationLock.unlock() }
        let value = lastMaintenanceResult
        lastMaintenanceResult = nil
        return value
    }

    private func persistCString(_ string: String) -> UnsafePointer<CChar>? {
        guard let ptr = strdup(string) else { return nil }
        allocatedCStrings.append(ptr)
        return UnsafePointer(ptr)
    }

    private func freeAllocatedCStrings() {
        for ptr in allocatedCStrings {
            free(ptr)
        }
        allocatedCStrings.removeAll()
    }
}
