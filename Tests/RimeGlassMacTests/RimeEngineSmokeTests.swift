import Foundation
import XCTest
import RimeGlassBridge
import RimeOpenCCData

private final class NotificationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [RimeNotificationEvent] = []

    func append(_ event: RimeNotificationEvent) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    func snapshot() -> [RimeNotificationEvent] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

private final class AsyncFlagBox: @unchecked Sendable {
    private let lock = NSLock()
    var value: Bool = false

    func set(_ newValue: Bool) {
        lock.lock()
        value = newValue
        lock.unlock()
    }

    func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

final class RimeEngineSmokeTests: XCTestCase {
    func testOpenCCDataAndEndToEndPinyinCandidateFlow() throws {
        // 1. Verify bundled OpenCC conversion resources exist
        let t2s = RimeOpenCCData.url.appendingPathComponent("t2s.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: t2s.path), "Expected OpenCC t2s.json at \(t2s.path)")

        // 2. Prepare temporary isolated Rime workspace with minimal table schemas
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RimeGlassSmoke-\(UUID().uuidString)", isDirectory: true)
        let sharedDir = root.appendingPathComponent("shared", isDirectory: true)
        let userDir = root.appendingPathComponent("user", isDirectory: true)
        let logDir = root.appendingPathComponent("logs", isDirectory: true)
        try FileManager.default.createDirectory(at: sharedDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let defaultYaml = """
        config_version: '1.0'
        schema_list:
          - schema: smoke
          - schema: smoke_alt
        menu:
          page_size: 5
        """
        let smokeSchemaYaml = """
        schema:
          schema_id: smoke
          name: 冒烟测试
          version: "1.0"
        switches:
          - name: ascii_mode
            reset: 0
            states: [ 中文, 西文 ]
        engine:
          processors:
            - ascii_composer
            - key_binder
            - speller
            - selector
            - navigator
            - express_editor
          segmentors:
            - ascii_segmentor
            - abc_segmentor
          translators:
            - table_translator
        speller:
          alphabet: zyxwvutsrqponmlkjihgfedcba
        translator:
          dictionary: smoke
        """
        let paddingEntries = (0..<250).map { "填充词\($0)\tzzz\t1" }.joined(separator: "\n")
        let smokeDictYaml = """
        ---
        name: smoke
        version: "1.0"
        sort: by_weight
        ...
        你好\tnihao\t100
        拟好\tnihao\t50
        液态\tyetai\t100
        液态玻璃\tyetaiboli\t90
        \(paddingEntries)
        """
        let smokeAltSchemaYaml = """
        schema:
          schema_id: smoke_alt
          name: 备选测试
          version: "1.0"
        switches:
          - name: ascii_mode
            reset: 0
            states: [ 中文, 西文 ]
        engine:
          processors:
            - ascii_composer
            - key_binder
            - speller
            - selector
            - navigator
            - express_editor
          segmentors:
            - ascii_segmentor
            - abc_segmentor
          translators:
            - table_translator
        speller:
          alphabet: zyxwvutsrqponmlkjihgfedcba
        translator:
          dictionary: smoke_alt
        """
        let smokeAltDictYaml = """
        ---
        name: smoke_alt
        version: "1.0"
        sort: by_weight
        ...
        测试\tceshi\t100
        \(paddingEntries)
        """

        try defaultYaml.write(to: sharedDir.appendingPathComponent("default.yaml"), atomically: true, encoding: .utf8)
        try smokeSchemaYaml.write(to: sharedDir.appendingPathComponent("smoke.schema.yaml"), atomically: true, encoding: .utf8)
        try smokeDictYaml.write(to: sharedDir.appendingPathComponent("smoke.dict.yaml"), atomically: true, encoding: .utf8)
        try smokeAltSchemaYaml.write(to: sharedDir.appendingPathComponent("smoke_alt.schema.yaml"), atomically: true, encoding: .utf8)
        try smokeAltDictYaml.write(to: sharedDir.appendingPathComponent("smoke_alt.dict.yaml"), atomically: true, encoding: .utf8)

        // 3. Boot RimeEngine and validate schemas, options, notifications, candidates, and commit
        let engine = RimeEngine()
        let recorder = NotificationRecorder()
        engine.onNotification = { event in
            recorder.append(event)
        }
        try engine.start(sharedDataDir: sharedDir, userDataDir: userDir, logDir: logDir)
        defer { engine.shutdown() }

        let schemas = engine.schemaList()
        XCTAssertEqual(
            schemas,
            [
                RimeSchemaInfo(id: "smoke", name: "冒烟测试"),
                RimeSchemaInfo(id: "smoke_alt", name: "备选测试")
            ]
        )

        let session = engine.createSession()
        XCTAssertNotEqual(session, 0, "Expected valid Rime session ID")
        defer { engine.destroySession(session) }

        XCTAssertEqual(engine.currentSchemaId(sessionId: session), "smoke")
        XCTAssertTrue(engine.selectSchema(sessionId: session, schemaId: "smoke_alt"))
        XCTAssertEqual(engine.currentSchemaId(sessionId: session), "smoke_alt")
        XCTAssertTrue(engine.selectSchema(sessionId: session, schemaId: "smoke"))
        XCTAssertEqual(engine.currentSchemaId(sessionId: session), "smoke")

        XCTAssertEqual(engine.stateLabel(sessionId: session, optionName: "ascii_mode", state: false), "中文")
        XCTAssertEqual(engine.stateLabel(sessionId: session, optionName: "ascii_mode", state: true), "西文")

        XCTAssertFalse(engine.getOption(sessionId: session, name: "ascii_mode"))
        engine.setOption(sessionId: session, name: "ascii_mode", value: true)
        XCTAssertTrue(engine.getOption(sessionId: session, name: "ascii_mode"))
        engine.setOption(sessionId: session, name: "ascii_mode", value: false)
        XCTAssertFalse(engine.getOption(sessionId: session, name: "ascii_mode"))

        let recordedEvents = recorder.snapshot()
        XCTAssertTrue(recordedEvents.contains(.schemaChanged("smoke_alt")))
        XCTAssertTrue(recordedEvents.contains(.optionChanged(name: "ascii_mode", enabled: true)))
        XCTAssertTrue(recordedEvents.contains(.optionChanged(name: "ascii_mode", enabled: false)))

        for scalar in "nihao".unicodeScalars {
            XCTAssertTrue(engine.processKey(sessionId: session, keycode: Int32(scalar.value), modifiers: 0))
        }

        let snapshot = try XCTUnwrap(engine.contextSnapshot(sessionId: session))
        XCTAssertEqual(snapshot.preedit, "nihao")
        XCTAssertEqual(snapshot.candidates.first?.text, "你好")

        let fetched = engine.fetchCandidates(sessionId: session, fromIndex: 0, limit: 5)
        XCTAssertEqual(fetched.map(\.text), ["你好", "拟好"])
        let pagedSlice = engine.fetchCandidates(sessionId: session, fromIndex: 1, limit: 1)
        XCTAssertEqual(pagedSlice.map(\.text), ["拟好"])

        XCTAssertTrue(engine.selectCandidate(sessionId: session, index: 0))
        let committed = engine.consumeCommit(sessionId: session)
        XCTAssertEqual(committed, "你好")

        let deploySemaphore = DispatchSemaphore(value: 0)
        let deploySuccess = AsyncFlagBox()
        engine.deployWorkspaceAsync { ok in
            deploySuccess.set(ok)
            deploySemaphore.signal()
        }
        XCTAssertEqual(deploySemaphore.wait(timeout: .now() + 15), .success)
        XCTAssertTrue(deploySuccess.get())

        let postDeploySession = engine.createSession()
        XCTAssertNotEqual(postDeploySession, 0, "Expected valid session ID after workspace deploy")
        defer { engine.destroySession(postDeploySession) }
        XCTAssertEqual(engine.currentSchemaId(sessionId: postDeploySession), "smoke")
        for scalar in "yetai".unicodeScalars {
            XCTAssertTrue(engine.processKey(sessionId: postDeploySession, keycode: Int32(scalar.value), modifiers: 0))
        }
        let postDeploySnapshot = try XCTUnwrap(engine.contextSnapshot(sessionId: postDeploySession))
        XCTAssertEqual(postDeploySnapshot.candidates.first?.text, "液态")
    }
}
