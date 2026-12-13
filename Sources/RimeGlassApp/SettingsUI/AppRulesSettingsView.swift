import AppKit
import Foundation
import RimeGlassCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct AppRulesSettingsView: View {
    @State private var newBundleIdentifier: String = ""
    @State private var newDisplayName: String = ""
    @State private var newInitialAsciiMode: Bool = true
    @State private var newPreeditOverride: PreeditDisplayMode? = nil
    @State private var newAutoSpaceEnabled: Bool = false
    @State private var newVimEscAutoAscii: Bool = true
    @State private var formFeedback: (isError: Bool, message: String)?

    private let preeditChoices: [PreeditDisplayMode?] = [nil, .inline, .panel]

    var body: some View {
        let rules = SettingsConfigBridge.currentConfig.appRules

        ScrollView {
            VStack(spacing: LiquidGlassTokens.Space.s4) {
                addRuleCard
                configuredRulesCard(rules: rules)
                resetRulesFooter
            }
            .frame(maxWidth: LiquidGlassTokens.Window.contentMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LiquidGlassTokens.Space.s5)
            .padding(.vertical, LiquidGlassTokens.Space.s4)
        }
    }

    private var addRuleCard: some View {
        LiquidGlassSectionCard("添加应用规则", systemImage: "plus.app") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                HStack(spacing: LiquidGlassTokens.Space.s2_5) {
                    TextField("应用名称（例如：备忘录）", text: $newDisplayName)
                        .textFieldStyle(.roundedBorder)

                    TextField("Bundle ID（例如：com.apple.Notes）", text: $newBundleIdentifier)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))

                    LiquidGlassGroup {
                        Button("从 .app 选择…") {
                            pickApplicationBundle()
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                    }
                }

                LiquidGlassHairlineDivider()

                HStack(spacing: 14) {
                    Toggle("初始英文", isOn: $newInitialAsciiMode)

                    HStack(spacing: 4) {
                        Text("窗内编码")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Picker("窗内编码", selection: $newPreeditOverride) {
                            ForEach(preeditChoices, id: \.self) { choice in
                                Text(preeditLabel(choice)).tag(choice)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 108)
                    }

                    Toggle("自动空格", isOn: $newAutoSpaceEnabled)
                    Toggle("Vim Esc", isOn: $newVimEscAutoAscii)
                }
                .font(.system(size: 12.5))

                LiquidGlassHairlineDivider()

                HStack {
                    if let feedback = formFeedback {
                        Label(feedback.message, systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(feedback.isError ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald)
                    }
                    Spacer()
                    LiquidGlassGroup {
                        Button("添加规则") {
                            addOrUpdateRule()
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.prominent))
                        .disabled(newBundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private func configuredRulesCard(rules: [AppRule]) -> some View {
        LiquidGlassSectionCard("已配置分应用策略", systemImage: "app.badge.checkmark") {
            LiquidGlassStatusPill("共 \(rules.count) 项", dotColor: rules.isEmpty ? Color.secondary.opacity(0.6) : LiquidGlassTokens.Accent.blue)
        } content: {
            if rules.isEmpty {
                Text("暂无分应用规则，所有应用将使用全局默认设置。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                        if index > 0 {
                            LiquidGlassHairlineDivider()
                                .padding(.vertical, 6)
                        }
                        ruleRow(rule)
                    }
                }
            }
        }
    }

    private var resetRulesFooter: some View {
        LiquidGlassSectionCard {
            HStack(spacing: LiquidGlassTokens.Space.s3) {
                Text("激活目标应用时按 Bundle ID 精确匹配，未匹配的应用沿用全局习惯与编码配置。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                LiquidGlassGroup {
                    Button("恢复默认应用规则") {
                        SettingsConfigBridge.update { $0.appRules = AppRuleEngine.defaultRules }
                        formFeedback = (false, "已恢复默认应用规则。")
                    }
                    .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                }
            }
        }
    }

    @ViewBuilder
    private func ruleRow(_ rule: AppRule) -> some View {
        let bundleID = rule.bundleIdentifier

        VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(bundleID)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(role: .destructive) {
                    deleteRule(bundleID: bundleID)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(LiquidGlassTokens.Accent.coral)
                        .padding(6)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("删除此规则")
            }

            HStack(spacing: 14) {
                Toggle("初始英文", isOn: boolBinding(
                    bundleID: bundleID,
                    get: { $0.initialAsciiMode },
                    set: { $0.initialAsciiMode = $1 }
                ))

                HStack(spacing: 4) {
                    Text("窗内编码")
                        .foregroundStyle(.secondary)
                    Picker("窗内编码", selection: preeditBinding(bundleID: bundleID)) {
                        ForEach(preeditChoices, id: \.self) { choice in
                            Text(preeditLabel(choice)).tag(choice)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 108)
                }

                Toggle("自动空格", isOn: boolBinding(
                    bundleID: bundleID,
                    get: { $0.autoSpaceEnabled },
                    set: { $0.autoSpaceEnabled = $1 }
                ))

                Toggle("Vim Esc", isOn: boolBinding(
                    bundleID: bundleID,
                    get: { $0.vimEscAutoAscii },
                    set: { $0.vimEscAutoAscii = $1 }
                ))
            }
            .font(.system(size: 12))
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private func boolBinding(
        bundleID: String,
        get read: @escaping @Sendable (AppRule) -> Bool,
        set write: @escaping @Sendable (inout AppRule, Bool) -> Void
    ) -> Binding<Bool> {
        Binding(
            get: {
                MainActor.assumeIsolated {
                    guard let rule = SettingsConfigBridge.currentConfig.appRules.first(where: { $0.bundleIdentifier == bundleID }) else {
                        return false
                    }
                    return read(rule)
                }
            },
            set: { newValue in
                MainActor.assumeIsolated {
                    SettingsConfigBridge.update { config in
                        guard let idx = config.appRules.firstIndex(where: { $0.bundleIdentifier == bundleID }) else {
                            return
                        }
                        write(&config.appRules[idx], newValue)
                    }
                }
            }
        )
    }

    private func preeditBinding(bundleID: String) -> Binding<PreeditDisplayMode?> {
        Binding(
            get: {
                MainActor.assumeIsolated {
                    SettingsConfigBridge.currentConfig.appRules.first(where: { $0.bundleIdentifier == bundleID })?.preeditOverride
                }
            },
            set: { newValue in
                MainActor.assumeIsolated {
                    SettingsConfigBridge.update { config in
                        guard let idx = config.appRules.firstIndex(where: { $0.bundleIdentifier == bundleID }) else {
                            return
                        }
                        config.appRules[idx].preeditOverride = newValue
                    }
                }
            }
        )
    }

    private func pickApplicationBundle() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.message = "选择一个 macOS 应用程序（.app）以提取 Bundle Identifier"
        panel.prompt = "选择应用"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let bundle = Bundle(url: url)
        if let bundleID = bundle?.bundleIdentifier, !bundleID.isEmpty {
            newBundleIdentifier = bundleID
            let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            newDisplayName = name
            formFeedback = nil
        } else {
            formFeedback = (true, "无法读取所选应用的 Bundle Identifier（\(url.lastPathComponent)）。")
        }
    }

    private func addOrUpdateRule() {
        let trimmedID = newBundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else {
            formFeedback = (true, "请填写或选择有效的应用 Bundle ID。")
            return
        }

        let trimmedName = newDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty ? trimmedID : trimmedName

        let newRule = AppRule(
            bundleIdentifier: trimmedID,
            displayName: resolvedName,
            initialAsciiMode: newInitialAsciiMode,
            preeditOverride: newPreeditOverride,
            autoSpaceEnabled: newAutoSpaceEnabled,
            vimEscAutoAscii: newVimEscAutoAscii
        )

        var updatedExisting = false
        SettingsConfigBridge.update { config in
            if let existingIndex = config.appRules.firstIndex(where: {
                $0.bundleIdentifier.caseInsensitiveCompare(trimmedID) == .orderedSame
            }) {
                config.appRules[existingIndex] = newRule
                updatedExisting = true
            } else {
                config.appRules.insert(newRule, at: 0)
            }
        }

        formFeedback = (
            false,
            updatedExisting ? "已更新「\(resolvedName)」的规则。" : "已添加「\(resolvedName)」的应用规则。"
        )
        newBundleIdentifier = ""
        newDisplayName = ""
    }

    private func deleteRule(bundleID: String) {
        SettingsConfigBridge.update { config in
            config.appRules.removeAll { $0.bundleIdentifier == bundleID }
        }
    }

    private func preeditLabel(_ mode: PreeditDisplayMode?) -> String {
        switch mode {
        case nil: "跟随全局"
        case .inline: "行内嵌入"
        case .panel: "窗内顶栏"
        }
    }
}
