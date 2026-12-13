import Foundation

public enum ModelKind: String, Codable, Sendable, Equatable {
    case octagram
    case predict
}

public struct DownloadableModel: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let filename: String
    public let downloadURL: String
    public let sha256: String
    public let sizeBytes: Int64
    public let license: String
    public let kind: ModelKind

    public init(
        id: String,
        displayName: String,
        filename: String,
        downloadURL: String,
        sha256: String,
        sizeBytes: Int64,
        license: String,
        kind: ModelKind
    ) {
        self.id = id
        self.displayName = displayName
        self.filename = filename
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
        self.license = license
        self.kind = kind
    }
}

public struct ModelManifest: Codable, Sendable, Equatable {
    public let version: Int
    public let models: [DownloadableModel]

    public init(version: Int, models: [DownloadableModel]) {
        self.version = version
        self.models = models
    }
}
