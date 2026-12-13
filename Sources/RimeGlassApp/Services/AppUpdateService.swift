import AppKit
import Foundation
import Observation
import RimeGlassCore
import os

@MainActor
@Observable
final class AppUpdateService {
    enum UpdateCheckState: Equatable {
        case idle
        case checking
        case upToDate(Date)
        case updateAvailable(AppcastItem)
        case failed(String)
    }

    static let defaultFeedURLString = "https://github.com/vvjfan/RimeGlass/releases/latest/download/appcast.xml"

    @ObservationIgnored private let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "AppUpdateService")
    @ObservationIgnored private let session: URLSession

    private(set) var state: UpdateCheckState = .idle
    let feedURL: URL
    let publicEdKey: String?

    var isEdDSAConfigured: Bool {
        guard let key = publicEdKey?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !key.isEmpty
    }

    var currentShortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    var currentBuildVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    init(bundle: Bundle = .main, session: URLSession = .shared) {
        self.session = session
        let rawFeed = (bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let rawFeed, !rawFeed.isEmpty, let parsedURL = URL(string: rawFeed) {
            self.feedURL = parsedURL
        } else {
            self.feedURL = URL(string: Self.defaultFeedURLString)!
        }

        let rawKey = (bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.publicEdKey = (rawKey?.isEmpty == false) ? rawKey : nil
    }

    func checkForUpdates(channel: UpdateChannel) async {
        guard state != .checking else { return }
        state = .checking

        var request = URLRequest(url: feedURL)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("RimeGlass/\(currentShortVersion) (macOS; arm64)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                if httpResponse.statusCode == 404 {
                    state = .failed("尚未发布可用的更新源（HTTP 404），当前版本 \(currentShortVersion) (\(currentBuildVersion)) 已正常就绪。")
                    return
                }
                guard (200...299).contains(httpResponse.statusCode) else {
                    state = .failed("检查更新失败：服务器返回 HTTP \(httpResponse.statusCode)。")
                    return
                }
            }

            let items = try AppcastParser.parse(data: data)
            if let latest = AppcastParser.latestUpdate(
                from: items,
                currentShortVersion: currentShortVersion,
                currentBuild: currentBuildVersion,
                channel: channel
            ) {
                state = .updateAvailable(latest)
            } else {
                state = .upToDate(Date())
            }
        } catch let error as AppcastParserError {
            logger.error("Appcast parse error: \(String(describing: error))")
            state = .failed("更新描述文件解析失败（appcast.xml 格式无效）。")
        } catch let urlError as URLError {
            logger.error("Update check network error: \(urlError.localizedDescription)")
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                state = .failed("无法检查更新：当前设备未连接互联网。")
            case .timedOut:
                state = .failed("检查更新超时，请稍后再试。")
            default:
                state = .failed("检查更新失败：\(urlError.localizedDescription)")
            }
        } catch {
            logger.error("Unexpected update error: \(error.localizedDescription)")
            state = .failed("检查更新失败：\(error.localizedDescription)")
        }
    }

    func openDownload(_ item: AppcastItem) {
        NSWorkspace.shared.open(item.downloadURL)
    }

    func openReleaseNotes(_ item: AppcastItem) {
        guard let url = item.releaseNotesURL else { return }
        NSWorkspace.shared.open(url)
    }
}
