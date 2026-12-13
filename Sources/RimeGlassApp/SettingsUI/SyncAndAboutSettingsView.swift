import AppKit
import RimeGlassCore
import SwiftUI

@MainActor
struct SyncAndAboutSettingsView: View {
    @AppStorage("RimeGlassUpdateChannel") private var updateChannel: String = "stable"
    @AppStorage("RimeGlassAutoCheckUpdates") private var autoCheckUpdates: Bool = true

    @State private var syncFeedback: (isError: Bool, message: String)?
    @State private var updatePlaceholderNotice: String?

    private struct ThirdPartyNoticeItem: Identifiable {
        let id: String
        let name: String
        let license: String
        let detail: String
    }

    private let thirdPartyItems: [ThirdPartyNoticeItem] = [
        ThirdPartyNoticeItem(id: "librime", name: "librime (v1.18.0)", license: "BSD-3-Clause", detail: "Rime 输入法核心引擎"),
        ThirdPartyNoticeItem(id: "librime-lua", name: "librime-lua", license: "BSD-3-Clause", detail: "Lua 扩展处理器与滤镜插件"),
        ThirdPartyNoticeItem(id: "librime-octagram", name: "librime-octagram", license: "BSD-3-Clause", detail: "八股文中文语法模型支持"),
        ThirdPartyNoticeItem(id: "librime-predict", name: "librime-predict", license: "BSD-3-Clause", detail: "词后上下文联想预测插件"),
        ThirdPartyNoticeItem(id: "librime-xcframework", name: "librime-xcframework", license: "BSD-3-Clause", detail: "静态预编译 macOS arm64 引擎包"),
        ThirdPartyNoticeItem(id: "rime-ice", name: "rime-ice（雾凇拼音）", license: "GPL-3.0", detail: "内置基础拼音方案与词库"),
        ThirdPartyNoticeItem(id: "opencc", name: "OpenCC", license: "Apache-2.0", detail: "简繁转换辞典与转换引擎")
    ]

    var body: some View {
        Form {
            dataIsolationSection
            syncSection
            sparkleSection
            aboutAndLicenseSection
        }
        .formStyle(.grouped)
    }

    private var dataIsolationSection: some View {
        Section("独立用户数据与日志目录") {
            VStack(alignment: .leading, spacing: 6) {
                Text("RimeGlass 使用完全独立的用户目录，与 Squirrel（~/Library/Rime）零冲突共存：")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LabeledContent("标准隔离路径") {
                    Text("~/Library/Application Support/RimeGlass/Rime/")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }

                LabeledContent("当前实际目录") {
                    Text(AppDelegate.rimeUserDataDir.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                LabeledContent("诊断日志目录") {
                    Text(AppDelegate.logsDir.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                HStack(spacing: 10) {
                    Button("打开用户数据目录") {
                        openDirectory(AppDelegate.rimeUserDataDir)
                    }
                    Button("打开诊断日志目录") {
                        openDirectory(AppDelegate.logsDir)
                    }
                }
                .padding(.top, 4)
            }
            .padding(.vertical, 2)
        }
    }

    private var syncSection: some View {
        Section("词库同步 (RimeSyncUserData)") {
            if let syncManager = AppDelegate.shared?.syncManager {
                VStack(alignment: .leading, spacing: 10) {
                    LabeledContent("同步目标目录") {
                        Text(syncManager.syncDirectoryPath)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                    }

                    HStack(spacing: 10) {
                        Button("选择同步目录…") {
                            pickSyncDirectory(manager: syncManager)
                        }
                        .disabled(syncManager.isSyncing)

                        Button {
                            syncFeedback = nil
                            syncManager.syncNow()
                        } label: {
                            HStack(spacing: 6) {
                                if syncManager.isSyncing {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                                Text(syncManager.isSyncing ? "正在同步…" : "立即同步词库")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(syncManager.isSyncing)
                    }

                    if let lastSyncDate = syncManager.lastSyncDate {
                        LabeledContent("最近同步时间") {
                            Text(lastSyncDate.formatted(date: .abbreviated, time: .standard))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let statusMessage = syncManager.lastSyncMessage, !statusMessage.isEmpty {
                        Label(statusMessage, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let feedback = syncFeedback {
                        Label(feedback.message, systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(feedback.isError ? Color.orange : Color.green)
                    }
                }
                .padding(.vertical, 2)
            } else {
                Text("同步管理器将在应用初始化完成后可用。")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var sparkleSection: some View {
        Section("应用更新（Sparkle 2 通道预留）") {
            Picker("更新通道", selection: $updateChannel) {
                Text("稳定版 (Stable)").tag("stable")
                Text("测试版 (Beta)").tag("beta")
            }
            .pickerStyle(.segmented)

            Toggle("自动后台检查新版本", isOn: $autoCheckUpdates)

            HStack {
                Button("检查更新…") {
                    let channelName = updateChannel == "beta" ? "Beta" : "稳定版"
                    updatePlaceholderNotice = "Sparkle 2 更新器将在正式签发构建中启用（当前选定：\(channelName)通道，当前版本 \(appVersionText)）。"
                }
                Spacer()
                Text("预留 Sparkle 2 appcast.xml 接口")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let notice = updatePlaceholderNotice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var aboutAndLicenseSection: some View {
        Section("关于 RimeGlass 与开源声明") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RimeGlass · 璃韵")
                            .font(.headline)
                        Text("版本 \(appVersionText) · macOS 26+ Apple Silicon (arm64)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("GPL-3.0")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }

                Text("本仓库整体遵循 GNU General Public License v3.0 (GPL-3.0) 开源协议发布。以下第三方开源组件按各自许可集成：")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                ForEach(thirdPartyItems) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                                .font(.callout.weight(.medium))
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.license)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var appVersionText: String {
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(shortVersion) (\(buildNumber))"
    }

    private func openDirectory(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    private func pickSyncDirectory(manager: RimeSyncManager) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "选择 Rime 词库同步目录（支持 iCloud Drive 或自定义 Git 同步目录）"
        panel.prompt = "选择目录"

        let expanded = (manager.syncDirectoryPath as NSString).expandingTildeInPath
        if !expanded.isEmpty, FileManager.default.fileExists(atPath: expanded) {
            panel.directoryURL = URL(fileURLWithPath: expanded, isDirectory: true)
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try manager.updateSyncDirectory(url.path)
            SettingsConfigBridge.update { $0.syncDirectoryPath = url.path }
            syncFeedback = (false, "已更新同步目录至：\(url.path)")
        } catch {
            syncFeedback = (true, "更新同步目录失败：\(error.localizedDescription)")
        }
    }
}
