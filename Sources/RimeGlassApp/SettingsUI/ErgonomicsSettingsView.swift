import RimeGlassCore
import SwiftUI

@MainActor
struct ErgonomicsSettingsView: View {
    private let shiftActions: [ShiftTapAction] = [.commitCode, .commitText, .clear, .noop]

    var body: some View {
        let config = SettingsConfigBridge.currentConfig

        Form {
            Section("Shift 短按切换") {
                Picker("左 Shift 短按行为", selection: SettingsConfigBridge.binding(
                    get: { $0.leftShiftAction },
                    set: { $0.leftShiftAction = $1 }
                )) {
                    ForEach(shiftActions, id: \.self) { action in
                        Text(shiftActionLabel(action)).tag(action)
                    }
                }

                Picker("右 Shift 短按行为", selection: SettingsConfigBridge.binding(
                    get: { $0.rightShiftAction },
                    set: { $0.rightShiftAction = $1 }
                )) {
                    ForEach(shiftActions, id: \.self) { action in
                        Text(shiftActionLabel(action)).tag(action)
                    }
                }

                Text("仅在无其他按键或修饰键介入的纯净短按时生效；组合输入大写（如 Shift + A）不会误触切换。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("系统键与编辑器协同") {
                Toggle("同步 CapsLock 大写锁定状态", isOn: SettingsConfigBridge.binding(
                    get: { $0.capsLockSync },
                    set: { $0.capsLockSync = $1 }
                ))

                Toggle("Vim Esc 自动切换至英文模式", isOn: SettingsConfigBridge.binding(
                    get: { $0.vimEscAutoAscii },
                    set: { $0.vimEscAutoAscii = $1 }
                ))

                Text("开启后，在非展开网格状态下按下 Esc，将清空未上屏编码、自动切换为英文并向宿主应用透传 Esc。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("智能中英自动空格 (AutoSpacer)") {
                Toggle("中英文混排上屏时自动插入半角空格", isOn: SettingsConfigBridge.binding(
                    get: { $0.autoSpaceEnabled },
                    set: { $0.autoSpaceEnabled = $1 }
                ))

                VStack(alignment: .leading, spacing: 8) {
                    Text("实时效果对比（连续提交“我用” + “macOS” + “开发” + “RimeGlass”）")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        previewBox(
                            title: "关闭自动空格",
                            text: formattedSequence(enabled: false),
                            isHighlighted: !config.autoSpaceEnabled
                        )

                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)

                        previewBox(
                            title: config.autoSpaceEnabled ? "开启自动空格（当前）" : "开启后效果",
                            text: formattedSequence(enabled: true),
                            isHighlighted: config.autoSpaceEnabled
                        )
                    }
                }
                .padding(.vertical, 4)

                Text("遇到安全密码输入框、中英文标点、已有空白字符或 URL/文件路径（如 https://）时会自动静默，不插入多余空格。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("内置快捷键") {
                LabeledContent("呼出 Rime 方案选单 (Switcher)") {
                    Text("Ctrl + `  或  F4")
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                }
                LabeledContent("展开 / 收起多行候选网格") {
                    Text("Tab（横向模式下）")
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func previewBox(title: String, text: String, isHighlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(isHighlighted ? Color.accentColor : .secondary)
            Text(text)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(
            isHighlighted ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isHighlighted ? Color.accentColor.opacity(0.5) : Color.secondary.opacity(0.2), lineWidth: 1)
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
