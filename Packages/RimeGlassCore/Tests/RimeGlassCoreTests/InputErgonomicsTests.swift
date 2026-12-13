import XCTest
@testable import RimeGlassCore

final class InputErgonomicsTests: XCTestCase {
    func testAutoSpacerInsertsSpaceBetweenCJKAndLatin() {
        let spacer = AutoSpacer()
        let res1 = spacer.formatCommit(precedingText: "我用", commitText: "macOS", isEnabled: true, isSecureField: false)
        XCTAssertEqual(res1.text, " macOS")
        XCTAssertTrue(res1.insertedLeadingSpace)

        let res2 = spacer.formatCommit(precedingText: "macOS", commitText: "开发", isEnabled: true, isSecureField: false)
        XCTAssertEqual(res2.text, " 开发")
        XCTAssertTrue(res2.insertedLeadingSpace)
    }

    func testAutoSpacerSkipsSecurePunctuationURLsAndExistingSpaces() {
        let spacer = AutoSpacer()
        XCTAssertFalse(spacer.formatCommit(precedingText: "我用", commitText: "macOS", isEnabled: true, isSecureField: true).insertedLeadingSpace)
        XCTAssertFalse(spacer.formatCommit(precedingText: "我用 ", commitText: "macOS", isEnabled: true, isSecureField: false).insertedLeadingSpace)
        XCTAssertFalse(spacer.formatCommit(precedingText: "https://", commitText: "rime", isEnabled: true, isSecureField: false).insertedLeadingSpace)
        XCTAssertFalse(spacer.formatCommit(precedingText: "我用，", commitText: "macOS", isEnabled: true, isSecureField: false).insertedLeadingSpace)
    }

    func testAppRuleEngineDefaultsForTerminalsAndEditors() {
        let engine = AppRuleEngine()
        let ghostty = engine.policy(for: "com.mitchellh.ghostty", globalPreeditMode: .inline, globalAutoSpace: true, globalVimEscAutoAscii: true)
        XCTAssertTrue(ghostty.initialAsciiMode)
        XCTAssertEqual(ghostty.preeditMode, .panel)
        XCTAssertFalse(ghostty.autoSpaceEnabled)

        let notes = engine.policy(for: "com.apple.Notes", globalPreeditMode: .inline, globalAutoSpace: true, globalVimEscAutoAscii: true)
        XCTAssertFalse(notes.initialAsciiMode)
        XCTAssertEqual(notes.preeditMode, .inline)
        XCTAssertTrue(notes.autoSpaceEnabled)
    }

    func testModifierTapDetectorDistinguishesTapFromChord() {
        var detector = ModifierTapDetector(tapThresholdSeconds: 0.3)

        // Pure short tap triggers left shift
        detector.onShiftDown(side: .left, at: 10.0)
        XCTAssertEqual(detector.onShiftUp(side: .left, at: 10.12), .left)

        // Typing a letter while holding Shift invalidates the tap
        detector.onShiftDown(side: .left, at: 20.0)
        detector.cancel()
        XCTAssertNil(detector.onShiftUp(side: .left, at: 20.12))

        // Holding too long does not trigger tap
        detector.onShiftDown(side: .right, at: 30.0)
        XCTAssertNil(detector.onShiftUp(side: .right, at: 30.6))
    }
}
