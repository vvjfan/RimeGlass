import Foundation
import XCTest
@testable import RimeGlassCore

final class AppcastParserTests: XCTestCase {
    private let sampleXML = """
    <?xml version="1.0" encoding="utf-8"?>
    <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
      <channel>
        <title>RimeGlass Updates</title>
        <item>
          <title>RimeGlass 0.2.0-beta.2</title>
          <pubDate>Sun, 13 Dec 2026 08:00:00 +0000</pubDate>
          <sparkle:channel>beta</sparkle:channel>
          <sparkle:version>12</sparkle:version>
          <sparkle:shortVersionString>0.2.0-beta.2</sparkle:shortVersionString>
          <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
          <sparkle:releaseNotesLink>https://github.com/vvjfan/RimeGlass/releases/tag/v0.2.0-beta.2</sparkle:releaseNotesLink>
          <enclosure
            url="https://github.com/vvjfan/RimeGlass/releases/download/v0.2.0-beta.2/RimeGlass-0.2.0-beta.2-arm64.pkg"
            length="18432000"
            type="application/octet-stream"
            sparkle:edSignature="TEST_SIG_BETA_2==" />
        </item>
        <item>
          <title>RimeGlass 0.2.0</title>
          <pubDate>Sun, 13 Dec 2026 06:00:00 +0000</pubDate>
          <sparkle:version>10</sparkle:version>
          <sparkle:shortVersionString>0.2.0</sparkle:shortVersionString>
          <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
          <sparkle:releaseNotesLink>https://github.com/vvjfan/RimeGlass/releases/tag/v0.2.0</sparkle:releaseNotesLink>
          <enclosure
            url="https://github.com/vvjfan/RimeGlass/releases/download/v0.2.0/RimeGlass-0.2.0-arm64.pkg"
            length="18400000"
            type="application/octet-stream"
            sparkle:version="10"
            sparkle:shortVersionString="0.2.0"
            sparkle:edSignature="TEST_SIG_STABLE==" />
        </item>
      </channel>
    </rss>
    """

    func testParseSparkle2AppcastItems() throws {
        let data = try XCTUnwrap(sampleXML.data(using: .utf8))
        let items = try AppcastParser.parse(data: data)

        XCTAssertEqual(items.count, 2)

        let betaItem = items[0]
        XCTAssertEqual(betaItem.title, "RimeGlass 0.2.0-beta.2")
        XCTAssertEqual(betaItem.version, "12")
        XCTAssertEqual(betaItem.shortVersionString, "0.2.0-beta.2")
        XCTAssertEqual(betaItem.channel, "beta")
        XCTAssertEqual(betaItem.minimumSystemVersion, "26.0")
        XCTAssertEqual(betaItem.contentLength, 18_432_000)
        XCTAssertEqual(betaItem.edSignature, "TEST_SIG_BETA_2==")
        XCTAssertEqual(
            betaItem.releaseNotesURL,
            URL(string: "https://github.com/vvjfan/RimeGlass/releases/tag/v0.2.0-beta.2")
        )

        let stableItem = items[1]
        XCTAssertEqual(stableItem.version, "10")
        XCTAssertEqual(stableItem.shortVersionString, "0.2.0")
        XCTAssertNil(stableItem.channel)
        XCTAssertEqual(stableItem.edSignature, "TEST_SIG_STABLE==")
    }

    func testChannelFilteringBetweenStableAndBeta() throws {
        let data = try XCTUnwrap(sampleXML.data(using: .utf8))
        let items = try AppcastParser.parse(data: data)

        let latestStable = AppcastParser.latestUpdate(
            from: items,
            currentShortVersion: "0.1.0",
            currentBuild: "1",
            channel: .stable
        )
        XCTAssertEqual(latestStable?.shortVersionString, "0.2.0")
        XCTAssertEqual(latestStable?.version, "10")

        let latestBeta = AppcastParser.latestUpdate(
            from: items,
            currentShortVersion: "0.1.0",
            currentBuild: "1",
            channel: .beta
        )
        XCTAssertEqual(latestBeta?.shortVersionString, "0.2.0-beta.2")
        XCTAssertEqual(latestBeta?.version, "12")
    }

    func testSemanticVersionAndBuildComparison() throws {
        let beta = try XCTUnwrap(SemanticVersion("0.2.0-beta.1"))
        let release = try XCTUnwrap(SemanticVersion("0.2.0"))
        let minorTen = try XCTUnwrap(SemanticVersion("0.10.0"))
        XCTAssertTrue(beta < release)
        XCTAssertTrue(release < minorTen)

        // Same build falls back to SemanticVersion comparison
        XCTAssertTrue(
            AppcastParser.isNewer(
                candidateShortVersion: "0.2.0",
                candidateBuild: "1",
                thanShortVersion: "0.2.0-beta.1",
                currentBuild: "1"
            )
        )
        XCTAssertTrue(
            AppcastParser.isNewer(
                candidateShortVersion: "0.10.0",
                candidateBuild: "1",
                thanShortVersion: "0.2.0",
                currentBuild: "1"
            )
        )

        // Higher numeric build number wins when versions match
        XCTAssertTrue(
            AppcastParser.isNewer(
                candidateShortVersion: "0.1.0",
                candidateBuild: "2",
                thanShortVersion: "0.1.0",
                currentBuild: "1"
            )
        )

        // Already up to date -> returns nil
        let data = try XCTUnwrap(sampleXML.data(using: .utf8))
        let items = try AppcastParser.parse(data: data)
        XCTAssertNil(
            AppcastParser.latestUpdate(
                from: items,
                currentShortVersion: "0.2.0",
                currentBuild: "10",
                channel: .stable
            )
        )
    }

    func testInvalidXMLErrorHandling() {
        XCTAssertThrowsError(try AppcastParser.parse(data: Data())) { error in
            XCTAssertEqual(error as? AppcastParserError, .emptyData)
        }

        let malformed = Data("<rss><channel><item></rss>".utf8)
        XCTAssertThrowsError(try AppcastParser.parse(data: malformed)) { error in
            guard case .invalidXML = error as? AppcastParserError else {
                XCTFail("Expected invalidXML error, got \(error)")
                return
            }
        }
    }
}
