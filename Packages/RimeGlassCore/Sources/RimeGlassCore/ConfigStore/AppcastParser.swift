import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public enum UpdateChannel: String, Sendable, Equatable, Codable, CaseIterable {
    case stable
    case beta
}

public struct SemanticVersion: Sendable, Equatable, Comparable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prereleaseIdentifiers: [String]

    public init(major: Int, minor: Int = 0, patch: Int = 0, prereleaseIdentifiers: [String] = []) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        self.prereleaseIdentifiers = prereleaseIdentifiers
    }

    public init?(_ rawString: String) {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let strippedPrefix: String
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            strippedPrefix = String(trimmed.dropFirst())
        } else {
            strippedPrefix = trimmed
        }

        // Ignore optional build metadata after '+' per SemVer 2.0.0
        let withoutBuildMeta = strippedPrefix.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? strippedPrefix
        let mainAndPre = withoutBuildMeta.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let corePart = String(mainAndPre[0])
        let coreComponents = corePart.split(separator: ".", omittingEmptySubsequences: false)
        guard !coreComponents.isEmpty, coreComponents.count <= 3 else { return nil }

        var parsedNumbers: [Int] = []
        for component in coreComponents {
            guard !component.isEmpty, let number = Int(component), number >= 0 else {
                return nil
            }
            parsedNumbers.append(number)
        }

        let major = parsedNumbers[0]
        let minor = parsedNumbers.count > 1 ? parsedNumbers[1] : 0
        let patch = parsedNumbers.count > 2 ? parsedNumbers[2] : 0

        let prerelease: [String]
        if mainAndPre.count > 1 {
            let preString = String(mainAndPre[1])
            guard !preString.isEmpty else { return nil }
            let ids = preString.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard ids.allSatisfy({ !$0.isEmpty }) else { return nil }
            prerelease = ids
        } else {
            prerelease = []
        }

        self.init(major: major, minor: minor, patch: patch, prereleaseIdentifiers: prerelease)
    }

    public var description: String {
        let base = "\(major).\(minor).\(patch)"
        if prereleaseIdentifiers.isEmpty {
            return base
        }
        return "\(base)-\(prereleaseIdentifiers.joined(separator: "."))"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        if lhs.prereleaseIdentifiers.isEmpty && rhs.prereleaseIdentifiers.isEmpty {
            return false
        }
        if lhs.prereleaseIdentifiers.isEmpty {
            return false // Release > prerelease
        }
        if rhs.prereleaseIdentifiers.isEmpty {
            return true // Prerelease < release
        }

        for (leftID, rightID) in zip(lhs.prereleaseIdentifiers, rhs.prereleaseIdentifiers) {
            if leftID == rightID { continue }
            switch (Int(leftID), Int(rightID)) {
            case let (.some(leftNum), .some(rightNum)):
                return leftNum < rightNum
            case (.some, .none):
                return true // Numeric identifiers have lower precedence than non-numeric
            case (.none, .some):
                return false
            case (.none, .none):
                return leftID.compare(rightID, options: .literal) == .orderedAscending
            }
        }

        return lhs.prereleaseIdentifiers.count < rhs.prereleaseIdentifiers.count
    }
}

public struct AppcastItem: Sendable, Equatable {
    public let title: String
    public let version: String
    public let shortVersionString: String
    public let channel: String?
    public let minimumSystemVersion: String?
    public let downloadURL: URL
    public let releaseNotesURL: URL?
    public let contentLength: Int64?
    public let edSignature: String?
    public let pubDate: String?

    public init(
        title: String,
        version: String,
        shortVersionString: String,
        channel: String? = nil,
        minimumSystemVersion: String? = nil,
        downloadURL: URL,
        releaseNotesURL: URL? = nil,
        contentLength: Int64? = nil,
        edSignature: String? = nil,
        pubDate: String? = nil
    ) {
        self.title = title
        self.version = version
        self.shortVersionString = shortVersionString
        self.channel = channel
        self.minimumSystemVersion = minimumSystemVersion
        self.downloadURL = downloadURL
        self.releaseNotesURL = releaseNotesURL
        self.contentLength = contentLength
        self.edSignature = edSignature
        self.pubDate = pubDate
    }
}

public enum AppcastParserError: Error, Equatable, Sendable {
    case emptyData
    case invalidXML(String)
}

public enum AppcastParser {
    public static func parse(data: Data) throws -> [AppcastItem] {
        guard !data.isEmpty else {
            throw AppcastParserError.emptyData
        }

        let delegate = SparkleAppcastXMLDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.delegate = delegate

        if !parser.parse() || delegate.parseError != nil || !delegate.openElementStack.isEmpty {
            if let err = delegate.parseError ?? parser.parserError {
                throw AppcastParserError.invalidXML(err.localizedDescription)
            }
            if !delegate.openElementStack.isEmpty {
                throw AppcastParserError.invalidXML("Unclosed XML elements: \(delegate.openElementStack.joined(separator: ", "))")
            }
            throw AppcastParserError.invalidXML("Unknown XML parsing failure")
        }

        guard delegate.sawRSSOrChannelRoot else {
            throw AppcastParserError.invalidXML("Missing <rss> or <channel> root element")
        }

        return delegate.items
    }

    public static func isNewer(
        candidateShortVersion: String,
        candidateBuild: String,
        thanShortVersion currentShortVersion: String,
        currentBuild: String
    ) -> Bool {
        let trimmedCandidateBuild = candidateBuild.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCurrentBuild = currentBuild.trimmingCharacters(in: .whitespacesAndNewlines)

        if let candidateBuildNumber = Int(trimmedCandidateBuild),
           let currentBuildNumber = Int(trimmedCurrentBuild),
           candidateBuildNumber > 0,
           currentBuildNumber > 0,
           candidateBuildNumber != currentBuildNumber {
            return candidateBuildNumber > currentBuildNumber
        }

        if let candidateSemVer = SemanticVersion(candidateShortVersion),
           let currentSemVer = SemanticVersion(currentShortVersion) {
            if candidateSemVer != currentSemVer {
                return candidateSemVer > currentSemVer
            }
        } else {
            let cmp = candidateShortVersion.compare(currentShortVersion, options: .numeric)
            if cmp != .orderedSame {
                return cmp == .orderedDescending
            }
        }

        return false
    }

    public static func latestUpdate(
        from items: [AppcastItem],
        currentShortVersion: String,
        currentBuild: String,
        channel: UpdateChannel
    ) -> AppcastItem? {
        let eligible = items.filter { item in
            let normalizedChannel = item.channel?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch channel {
            case .stable:
                return normalizedChannel == nil || normalizedChannel?.isEmpty == true || normalizedChannel == "stable"
            case .beta:
                return normalizedChannel == nil || normalizedChannel?.isEmpty == true || normalizedChannel == "stable" || normalizedChannel == "beta"
            }
        }

        var best: AppcastItem?
        for item in eligible {
            guard isNewer(
                candidateShortVersion: item.shortVersionString,
                candidateBuild: item.version,
                thanShortVersion: currentShortVersion,
                currentBuild: currentBuild
            ) else {
                continue
            }

            if let existing = best {
                if isNewer(
                    candidateShortVersion: item.shortVersionString,
                    candidateBuild: item.version,
                    thanShortVersion: existing.shortVersionString,
                    currentBuild: existing.version
                ) {
                    best = item
                }
            } else {
                best = item
            }
        }
        return best
    }
}

private final class SparkleAppcastXMLDelegate: NSObject, XMLParserDelegate {
    private struct DraftItem {
        var title: String = ""
        var version: String?
        var shortVersionString: String?
        var channel: String?
        var minimumSystemVersion: String?
        var downloadURLString: String?
        var releaseNotesURLString: String?
        var contentLength: Int64?
        var edSignature: String?
        var pubDate: String?
    }

    var items: [AppcastItem] = []
    var sawRSSOrChannelRoot = false
    var parseError: Error?
    var openElementStack: [String] = []

    private var currentDraft: DraftItem?
    private var currentElementName: String = ""
    private var currentTextBuffer: String = ""

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        if self.parseError == nil {
            self.parseError = parseError
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let lower = elementName.lowercased()
        openElementStack.append(lower)
        if lower == "rss" || lower == "channel" {
            sawRSSOrChannelRoot = true
        }

        if lower == "item" {
            currentDraft = DraftItem()
            currentElementName = ""
            currentTextBuffer = ""
            return
        }

        guard var draft = currentDraft else { return }
        currentElementName = lower
        currentTextBuffer = ""

        if lower == "enclosure" {
            if let urlStr = attributeValue(in: attributeDict, matching: "url"), !urlStr.isEmpty {
                draft.downloadURLString = urlStr
            }
            if let lengthStr = attributeValue(in: attributeDict, matching: "length"),
               let length = Int64(lengthStr.trimmingCharacters(in: .whitespacesAndNewlines)) {
                draft.contentLength = length
            }
            if let ver = attributeValue(in: attributeDict, matching: "sparkle:version"), !ver.isEmpty {
                draft.version = ver
            }
            if let shortVer = attributeValue(in: attributeDict, matching: "sparkle:shortVersionString"), !shortVer.isEmpty {
                draft.shortVersionString = shortVer
            }
            if let sig = attributeValue(in: attributeDict, matching: "sparkle:edSignature"), !sig.isEmpty {
                draft.edSignature = sig
            }
            currentDraft = draft
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard currentDraft != nil, !currentElementName.isEmpty else { return }
        currentTextBuffer.append(string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let lower = elementName.lowercased()
        if let last = openElementStack.last, last == lower {
            openElementStack.removeLast()
        } else {
            if parseError == nil {
                parseError = AppcastParserError.invalidXML("Mismatched closing tag </\(elementName)>")
            }
        }
        if lower == "item" {
            if let draft = currentDraft,
               let urlString = draft.downloadURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
               let downloadURL = URL(string: urlString),
               let shortVersion = (draft.shortVersionString ?? draft.version)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !shortVersion.isEmpty {
                let version = (draft.version ?? shortVersion).trimmingCharacters(in: .whitespacesAndNewlines)
                let releaseNotesURL: URL? = draft.releaseNotesURLString
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .flatMap { $0.isEmpty ? nil : URL(string: $0) }
                let item = AppcastItem(
                    title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                    version: version,
                    shortVersionString: shortVersion,
                    channel: draft.channel.flatMap { $0.isEmpty ? nil : $0 },
                    minimumSystemVersion: draft.minimumSystemVersion.flatMap { $0.isEmpty ? nil : $0 },
                    downloadURL: downloadURL,
                    releaseNotesURL: releaseNotesURL,
                    contentLength: draft.contentLength,
                    edSignature: draft.edSignature.flatMap { $0.isEmpty ? nil : $0 },
                    pubDate: draft.pubDate.flatMap { $0.isEmpty ? nil : $0 }
                )
                items.append(item)
            }
            currentDraft = nil
            currentElementName = ""
            currentTextBuffer = ""
            return
        }

        guard var draft = currentDraft else { return }
        let trimmed = currentTextBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch lower {
        case "title":
            draft.title = trimmed
        case "sparkle:version", "version":
            if !trimmed.isEmpty { draft.version = trimmed }
        case "sparkle:shortversionstring", "shortversionstring":
            if !trimmed.isEmpty { draft.shortVersionString = trimmed }
        case "sparkle:channel", "channel":
            if !trimmed.isEmpty { draft.channel = trimmed }
        case "sparkle:minimumsystemversion", "minimumsystemversion":
            if !trimmed.isEmpty { draft.minimumSystemVersion = trimmed }
        case "sparkle:releasenoteslink", "releasenoteslink":
            if !trimmed.isEmpty { draft.releaseNotesURLString = trimmed }
        case "pubdate":
            if !trimmed.isEmpty { draft.pubDate = trimmed }
        default:
            break
        }
        currentDraft = draft
        currentElementName = ""
        currentTextBuffer = ""
    }

    private func attributeValue(in dict: [String: String], matching key: String) -> String? {
        if let direct = dict[key] { return direct }
        let lowerKey = key.lowercased()
        return dict.first { $0.key.lowercased() == lowerKey }?.value
    }
}
