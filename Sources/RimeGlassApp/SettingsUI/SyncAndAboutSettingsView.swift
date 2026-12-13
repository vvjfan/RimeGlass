import AppKit
import RimeGlassCore
import SwiftUI

@MainActor
struct SyncAndAboutSettingsView: View {
    @AppStorage("RimeGlassUpdateChannel") private var updateChannel: String = "stable"
    @AppStorage("RimeGlassAutoCheckUpdates") private var autoCheckUpdates: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var syncFeedback: (isError: Bool, message: String)?
    @State private var didCopyMetadata = false
    @State private var showThirdPartyLicenses = false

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
        ScrollView {
            VStack(spacing: LiquidGlassTokens.Space.s4) {
                compactAboutHeroCard
                syncSection
                sparkleSection
                dataIsolationSection
                collapsibleLicenseSection
            }
            .frame(maxWidth: LiquidGlassTokens.Window.contentMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LiquidGlassTokens.Space.s5)
            .padding(.vertical, LiquidGlassTokens.Space.s4)
        }
    }

    // MARK: - Compact About Header (~120pt so Sync & Update fit above the fold)

    private var compactAboutHeroCard: some View {
        LiquidGlassSectionCard {
            HStack(spacing: LiquidGlassTokens.Space.s4) {
                let iconImage: NSImage? = NSApp.applicationIconImage ?? NSImage(named: NSImage.applicationIconName)
                if let iconImage {
                    Image(nsImage: iconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(
                            width: LiquidGlassTokens.IconSize.aboutAppIcon,
                            height: LiquidGlassTokens.IconSize.aboutAppIcon
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .shadow(color: Color.black.opacity(0.18), radius: 8, y: 3)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("RimeGlass · 璃韵")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.primary)

                        LiquidGlassMicroBadge(
                            "GPL-3.0",
                            tint: LiquidGlassTokens.Accent.blue.opacity(0.45),
                            solidFallback: LiquidGlassTokens.Accent.blue
                        )
                    }

                    Text("原生 macOS 26 Liquid Glass 中文输入法 · 兼容 librime 1.18 与 Squirrel 生态")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Button {
                        copyAboutMetadata()
                    } label: {
                        HStack(spacing: 6) {
                            Text(metadataSummaryLine)
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Image(systemName: didCopyMetadata ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(didCopyMetadata ? LiquidGlassTokens.Accent.emerald : .secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.xs, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("点击复制版本与运行环境信息")
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var syncSection: some View {
        LiquidGlassSectionCard("词库同步 (RimeSyncUserData)", systemImage: "arrow.triangle.2.circlepath") {
            if let syncManager = AppDelegate.shared?.syncManager {
                if syncManager.isSyncing {
                    LiquidGlassStatusPill("正在同步", dotColor: LiquidGlassTokens.Accent.amber)
                } else if syncManager.lastSyncDate != nil {
                    LiquidGlassStatusPill("已同步", dotColor: LiquidGlassTokens.Accent.emerald)
                } else {
                    LiquidGlassStatusPill("就绪", dotColor: LiquidGlassTokens.Accent.blue)
                }
            }
        } content: {
            if let syncManager = AppDelegate.shared?.syncManager {
                VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                    HStack(alignment: .top, spacing: 12) {
                        Text("同步目标目录")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(syncManager.syncDirectoryPath)
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                    }

                    LiquidGlassHairlineDivider()

                    HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                        LiquidGlassGroup(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                            HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                                Button("选择同步目录…") {
                                    pickSyncDirectory(manager: syncManager)
                                }
                                .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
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
                                .buttonStyle(LiquidGlassActionButtonStyle(.prominent))
                                .disabled(syncManager.isSyncing)
                            }
                        }

                        Spacer()

                        if let lastSyncDate = syncManager.lastSyncDate {
                            Text("最近：\(lastSyncDate.formatted(date: .abbreviated, time: .shortened))")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let statusMessage = syncManager.lastSyncMessage, !statusMessage.isEmpty {
                        Label(statusMessage, systemImage: "info.circle")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    if let feedback = syncFeedback {
                        Label(feedback.message, systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(feedback.isError ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald)
                    }
                }
            } else {
                Text("同步管理器将在应用初始化完成后可用。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var sparkleSection: some View {
        LiquidGlassSectionCard("应用更新（Sparkle 2 Appcast）", systemImage: "arrow.down.app") {
            if let updater = AppDelegate.shared?.updateService {
                updaterStatusPill(for: updater.state)
            }
        } content: {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                HStack {
                    Text("更新通道")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("更新通道", selection: $updateChannel) {
                        Text("稳定版 (Stable)").tag("stable")
                        Text("测试版 (Beta)").tag("beta")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }

                LiquidGlassHairlineDivider()

                Toggle("自动后台检查新版本", isOn: $autoCheckUpdates)
                    .font(.system(size: 13, weight: .medium))

                if let updater = AppDelegate.shared?.updateService {
                    LiquidGlassHairlineDivider()

                    HStack {
                        Text("Appcast 源")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(updater.feedURL.absoluteString)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                        LiquidGlassGroup {
                            Button {
                                let selectedChannel = UpdateChannel(rawValue: updateChannel) ?? .stable
                                Task {
                                    await updater.checkForUpdates(channel: selectedChannel)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if updater.state == .checking {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                    Text(updater.state == .checking ? "正在检查更新…" : "检查更新…")
                                }
                            }
                            .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                            .disabled(updater.state == .checking)
                        }

                        Spacer()

                        Text(updater.isEdDSAConfigured ? "Sparkle EdDSA 签名验证已配置" : "开发构建（未嵌入 Sparkle 公钥）")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    switch updater.state {
                    case .idle, .checking:
                        EmptyView()
                    case let .upToDate(checkedAt):
                        Label(
                            "已是最新版本 \(appVersionText)（检查于 \(checkedAt.formatted(date: .omitted, time: .shortened))）",
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(LiquidGlassTokens.Accent.emerald)
                    case let .updateAvailable(item):
                        VStack(alignment: .leading, spacing: 8) {
                            Label(
                                "发现新版本：\(item.shortVersionString) (\(item.version))",
                                systemImage: "arrow.down.circle.fill"
                            )
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(LiquidGlassTokens.Accent.blue)

                            LiquidGlassGroup(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                                HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                                    Button("下载安装包 (.pkg)") {
                                        updater.openDownload(item)
                                    }
                                    .buttonStyle(LiquidGlassActionButtonStyle(.prominent))

                                    if item.releaseNotesURL != nil {
                                        Button("查看发行说明") {
                                            updater.openReleaseNotes(item)
                                        }
                                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                                    }
                                }
                            }
                        }
                    case let .failed(message):
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(LiquidGlassTokens.Accent.amber)
                    }
                } else {
                    Text("当前版本 \(appVersionText)（更新检查器初始化中）")
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var dataIsolationSection: some View {
        LiquidGlassSectionCard("独立用户数据与日志目录", systemImage: "externaldrive.badge.checkmark") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2_5) {
                Text("RimeGlass 使用完全独立的用户目录，与 Squirrel（~/Library/Rime）零冲突共存：")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                pathRow(title: "标准隔离路径", path: "~/Library/Application Support/RimeGlass/Rime/")
                LiquidGlassHairlineDivider()
                pathRow(title: "当前实际目录", path: AppDelegate.rimeUserDataDir.path)
                LiquidGlassHairlineDivider()
                pathRow(title: "诊断日志目录", path: AppDelegate.logsDir.path)

                LiquidGlassGroup(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                    HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                        Button("打开用户数据目录") {
                            openDirectory(AppDelegate.rimeUserDataDir)
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))

                        Button("打开诊断日志目录") {
                            openDirectory(AppDelegate.logsDir)
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private var collapsibleLicenseSection: some View {
        LiquidGlassSectionCard {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2_5) {
                Button {
                    withAnimation(reduceMotion ? nil : LiquidGlassTokens.Motion.disclosure) {
                        showThirdPartyLicenses.toggle()
                    }
                } label: {
                    HStack(spacing: LiquidGlassTokens.Space.s2) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(LiquidGlassTokens.Accent.violet)
                        Text("开源声明与第三方组件许可")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(thirdPartyItems.count) 项")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showThirdPartyLicenses ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showThirdPartyLicenses {
                    Text("本仓库整体遵循 GNU General Public License v3.0 (GPL-3.0) 开源协议发布。以下第三方开源组件按各自许可集成：")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)

                    ForEach(thirdPartyItems) { item in
                        LiquidGlassHairlineDivider()
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                Text(item.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(item.license)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pathRow(title: String, path: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(path)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    @ViewBuilder
    private func updaterStatusPill(for state: AppUpdateService.UpdateCheckState) -> some View {
        switch state {
        case .idle:
            LiquidGlassStatusPill("v\(shortVersionOnly)", dotColor: LiquidGlassTokens.Accent.blue)
        case .checking:
            LiquidGlassStatusPill("检查更新中", dotColor: LiquidGlassTokens.Accent.amber)
        case .upToDate:
            LiquidGlassStatusPill("已是最新", dotColor: LiquidGlassTokens.Accent.emerald)
        case let .updateAvailable(item):
            LiquidGlassStatusPill("\(shortVersionOnly) → v\(item.shortVersionString)", dotColor: LiquidGlassTokens.Accent.blue)
        case .failed:
            LiquidGlassStatusPill("检查异常", dotColor: LiquidGlassTokens.Accent.amber)
        }
    }

    private var shortVersionOnly: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.3"
    }

    private var appVersionText: String {
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(shortVersionOnly) (\(buildNumber))"
    }

    private var metadataSummaryLine: String {
        "版本 \(appVersionText) · macOS 26+ Apple Silicon (arm64) · GPL-3.0"
    }

    private func copyAboutMetadata() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        _ = pasteboard.setString("RimeGlass \(metadataSummaryLine)", forType: .string)
        didCopyMetadata = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            didCopyMetadata = false
        }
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
