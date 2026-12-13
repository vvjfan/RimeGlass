import Foundation
import XCTest
import RimeGlassBridge
import RimeOpenCCData

final class RimeEngineSmokeTests: XCTestCase {
    func testOpenCCDataAndEndToEndPinyinCandidateFlow() throws {
        // 1. Verify bundled OpenCC conversion resources exist
        let t2s = RimeOpenCCData.url.appendingPathComponent("t2s.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: t2s.path), "Expected OpenCC t2s.json at \(t2s.path)")

        // 2. Prepare temporary isolated Rime workspace with a minimal table schema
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
        """

        try defaultYaml.write(to: sharedDir.appendingPathComponent("default.yaml"), atomically: true, encoding: .utf8)
        try smokeSchemaYaml.write(to: sharedDir.appendingPathComponent("smoke.schema.yaml"), atomically: true, encoding: .utf8)
        try smokeDictYaml.write(to: sharedDir.appendingPathComponent("smoke.dict.yaml"), atomically: true, encoding: .utf8)

        // 3. Boot RimeEngine and validate input -> candidate -> select -> commit
        let engine = RimeEngine()
        try engine.start(sharedDataDir: sharedDir, userDataDir: userDir, logDir: logDir)
        defer { engine.shutdown() }

        let session = engine.createSession()
        XCTAssertNotEqual(session, 0, "Expected valid Rime session ID")
        defer { engine.destroySession(session) }

        for scalar in "nihao".unicodeScalars {
            XCTAssertTrue(engine.processKey(sessionId: session, keycode: Int32(scalar.value), modifiers: 0))
        }

        let snapshot = try XCTUnwrap(engine.contextSnapshot(sessionId: session))
        XCTAssertEqual(snapshot.preedit, "nihao")
        XCTAssertEqual(snapshot.candidates.first?.text, "你好")

        let fetched = engine.fetchCandidates(sessionId: session, fromIndex: 0, limit: 5)
        XCTAssertEqual(fetched.map(\.text), ["你好", "拟好"])

        XCTAssertTrue(engine.selectCandidate(sessionId: session, index: 0))
        let committed = engine.consumeCommit(sessionId: session)
        XCTAssertEqual(committed, "你好")
    }
}
