import XCTest
@testable import RimeGlassCore

final class SquirrelSkinParserTests: XCTestCase {
    func testDecodesABGRColorsByDefault() {
        // 0xAABBGGRR => A=0xEE, B=0x3A, G=0xFA, R=0x0A -> R=10, G=250, B=58
        let color = SquirrelColorDecoder.decode("0xEE3AFA0A", format: .abgr)
        XCTAssertNotNil(color)
        XCTAssertEqual(color!.r, 10.0 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.g, 250.0 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.b, 58.0 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.a, 238.0 / 255.0, accuracy: 0.001)
    }

    func testDecodesRGBAColorFormat() {
        let color = SquirrelColorDecoder.decode("0x2E3440EB", format: .rgba)
        XCTAssertNotNil(color)
        XCTAssertEqual(color!.r, 0x2E / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.g, 0x34 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.b, 0x40 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.a, 0xEB / 255.0, accuracy: 0.001)
    }

    func testDecodesARGB6DigitColor() {
        let color = SquirrelColorDecoder.decode("0x07C160", format: .argb)
        XCTAssertNotNil(color)
        XCTAssertEqual(color!.r, 0x07 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.g, 0xC1 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.b, 0x60 / 255.0, accuracy: 0.001)
        XCTAssertEqual(color!.a, 1.0, accuracy: 0.001)
    }

    func testParsesNordYamlSnippet() {
        let yaml = """
        nord:
          name: "远山 / Nord"
          author: Mirtle
          color_format: rgba
          color_space: display_p3
          back_color: 0x2E3440EB
          hilited_candidate_back_color: 0x5E81ACFF
          hilited_candidate_text_color: 0xFFFFFFFF
          corner_radius: 14
          inline_preedit: true
        """
        let scheme = SquirrelSkinParser.parse(yaml: yaml)
        XCTAssertEqual(scheme.identifier, "nord")
        XCTAssertEqual(scheme.name, "远山 / Nord")
        XCTAssertEqual(scheme.colorFormat, .rgba)
        XCTAssertEqual(scheme.colorSpace, .displayP3)
        XCTAssertEqual(scheme.cornerRadius, 14)
        XCTAssertEqual(scheme.inlinePreedit, true)
        XCTAssertNotNil(scheme.backColor)
        XCTAssertEqual(scheme.hilitedCandidateTextColor?.r ?? 0, 1.0, accuracy: 0.001)
    }
}
