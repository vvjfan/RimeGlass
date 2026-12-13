import RimeGlassCore
import SwiftUI

@MainActor
struct ErgonomicsSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private let shiftActions: [ShiftTapAction] = [.commitCode, .commitText, .clear, .noop]

    var body: some View {
        let config = SettingsConfigBridge.currentConfig

        ScrollView {
            VStack(spacing: LiquidGlassTokens.Space.s4) {
                shiftSwitchCard
                editorIntegrationCard
                autoSpacerCard(config: config)
                shortcutsCard
            }
            .frame(maxWidth: LiquidGlassTokens.Window.contentMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LiquidGlassTokens.Space.s5)
            .padding(.vertical, LiquidGlassTokens.Space.s4)
        }
    }

    private var shiftSwitchCard: some View {
        LiquidGlassSectionCard("Shift 短按切换", systemImage: "shift") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                HStack {
                    Text("左 Shift 短按行为")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("左 Shift 短按行为", selection: SettingsConfigBridge.binding(
                        get: { $0.leftShiftAction },
                        set: { $0.leftShiftAction = $1 }
                    )) {
                        ForEach(shiftActions, id: \.self) { action in
                            Text(shiftActionLabel(action)).tag(action)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 210)
                }

                LiquidGlassHairlineDivider()

                HStack {
                    Text("右 Shift 短按行为")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("右 Shift 短按行为", selection: SettingsConfigBridge.binding(
                        get: { $0.rightShiftAction },
                        set: { $0.rightShiftAction = $1 }
                    )) {
                        ForEach(shiftActions, id: \.self) { action in
                            Text(shiftActionLabel(action)).tag(action)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 210)
                }

                LiquidGlassHairlineDivider()

                Text("仅在无其他按键或修饰键介入的纯净短按时生效；组合输入大写（如 Shift + A）不会误触切换。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var editorIntegrationCard: some View {
        LiquidGlassSectionCard("系统键与编辑器协同", systemImage: "keyboard") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                Toggle("同步 CapsLock 大写锁定状态", isOn: SettingsConfigBridge.binding(
                    get: { $0.capsLockSync },
                    set: { $0.capsLockSync = $1 }
                ))
                .font(.system(size: 13, weight: .medium))

                LiquidGlassHairlineDivider()

                Toggle("Vim Esc 自动切换至英文模式", isOn: SettingsConfigBridge.binding(
                    get: { $0.vimEscAutoAscii },
                    set: { $0.vimEscAutoAscii = $1 }
                ))
                .font(.system(size: 13, weight: .medium))

                Text("开启后，在非展开网格状态下按下 Esc，将清空未上屏编码、自动切换为英文并向宿主应用透传 Esc。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func autoSpacerCard(config: FrontendConfig) -> some View {
        LiquidGlassSectionCard("智能中英自动空格 (AutoSpacer)", systemImage: "space") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                Toggle("中英文混排上屏时自动插入半角空格", isOn: SettingsConfigBridge.binding(
                    get: { $0.autoSpaceEnabled },
                    set: { $0.autoSpaceEnabled = $1 }
                ))
                .font(.system(size: 13, weight: .medium))

                LiquidGlassHairlineDivider()

                VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2) {
                    Text("实时效果对比（连续提交“我用” + “macOS” + “开发” + “RimeGlass”）")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: LiquidGlassTokens.Space.s3) {
                        previewBox(
                            title: "关闭自动空格",
                            text: formattedSequence(enabled: false),
                            isHighlighted: !config.autoSpaceEnabled
                        )

                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)

                        previewBox(
                            title: config.autoSpaceEnabled ? "开启自动空格" : "开启后效果",
                            text: formattedSequence(enabled: true),
                            isHighlighted: config.autoSpaceEnabled
                        )
                    }
                }

                Text("遇到安全密码输入框、中英文标点、已有空白字符或 URL/文件路径（如 https://）时会自动静默，不插入多余空格。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var shortcutsCard: some View {
        LiquidGlassSectionCard("内置快捷键", systemImage: "command") {
            VStack(spacing: LiquidGlassTokens.Space.s2_5) {
                HStack {
                    Text("呼出 Rime 方案选单 (Switcher)")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    HStack(spacing: 6) {
                        LiquidGlassKeycap("Ctrl + `")
                        Text("或")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        LiquidGlassKeycap("F4")
                    }
                }

                LiquidGlassHairlineDivider()

                HStack {
                    Text("展开 / 收起多行候选网格")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    HStack(spacing: 6) {
                        LiquidGlassKeycap("Tab")
                        Text("横向模式下")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func previewBox(title: String, text: String, isHighlighted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.md, style: .continuous)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isHighlighted ? LiquidGlassTokens.Accent.blue : .secondary)
                Spacer()
                if isHighlighted {
                    LiquidGlassMicroBadge("当前")
                }
            }
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(11)
        .background(
            isHighlighted
                ? LiquidGlassTokens.Accent.blue.opacity(colorScheme == .dark ? 0.14 : 0.08)
                : Color.black.opacity(colorScheme == .dark ? 0.24 : 0.03),
            in: shape
        )
        .overlay(
            shape.strokeBorder(
                isHighlighted
                    ? LiquidGlassTokens.Accent.blue.opacity(0.65)
                    : Color.primary.opacity(contrast == .increased ? 0.28 : 0.09),
                lineWidth: isHighlighted ? 1.5 : 0.5
            )
        )
    }

    private func formattedSequence(enabled: Bool) -> String {
        let tokens = ["我用", "macOS", "开发", "RimeGlass"]
        let spacer = AutoSpacer()
        var buffer = ""
        for token in tokens {
            let result = spacer.formatCommit(
                precedingText: buffer.isEmpty ? nil : buffer,
                commitText: token,
                isEnabled: enabled,
                isSecureField: false
            )
            buffer += result.text
        }
        return buffer
    }

    private func shiftActionLabel(_ action: ShiftTapAction) -> String {
        switch action {
        case .commitCode: "上屏原始编码并切换"
        case .commitText: "上屏首选候选并切换"
        case .clear: "清空编码并切换"
        case .noop: "仅在无编码时切换"
        }
    }
}
