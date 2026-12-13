import RimeGlassCore
import SwiftUI

@MainActor
struct AppearanceSettingsView: View {
    @State private var selectedPresetID: String = SquirrelSkinPreset.builtInPresets[0].id
    @State private var yamlInput: String = SquirrelSkinPreset.builtInPresets[0].yaml
    @State private var parseFeedback: (isError: Bool, message: String)?
    @State private var previewBackdropStyle: PreviewBackdropStyle = .whiteDocument

    private let themeModes: [ThemeSourceMode] = [.nativeLiquidGlass, .squirrelSkin]
    private let glassMaterials: [GlassMaterialStyle] = [.regular, .clear]
    private let tintPresets: [GlassTintPreset] = [.adaptive, .accent, .teal, .amber]
    private let selectionPillStyles: [SelectionPillStyle] = [.glass, .accent]
    private let layoutModes: [CandidateLayoutMode] = [.horizontal, .vertical]
    private let preeditModes: [PreeditDisplayMode] = [.inline, .panel]
    private let densities: [DensityPreset] = [.compact, .standard, .relaxed]
    private let blendModes: [SquirrelGlassBlendMode] = [.glassTint, .faithful]

    var body: some View {
        let config = SettingsConfigBridge.currentConfig
        let appearance = config.appearance

        VStack(spacing: 0) {
            previewHeader(appearance: appearance)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 12)
                .background(.bar)

            Divider()

            Form {
                Section("主题来源") {
                    Picker("外观模式", selection: themeModeBinding) {
                        ForEach(themeModes, id: \.self) { mode in
                            Text(themeModeLabel(mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if appearance.themeSourceMode == .nativeLiquidGlass {
                    Section("原生 Liquid Glass 材质") {
                        Picker("玻璃材质", selection: SettingsConfigBridge.binding(
                            get: { $0.appearance.glassMaterialStyle },
                            set: { $0.appearance.glassMaterialStyle = $1 }
                        )) {
                            ForEach(glassMaterials, id: \.self) { style in
                                Text(materialLabel(style)).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("玻璃色调 (Tint)", selection: SettingsConfigBridge.binding(
                            get: { $0.appearance.tintPreset },
                            set: { $0.appearance.tintPreset = $1 }
                        )) {
                            ForEach(tintPresets, id: \.self) { preset in
                                Text(tintLabel(preset)).tag(preset)
                            }
                        }

                        Picker("选中高亮胶囊", selection: SettingsConfigBridge.binding(
                            get: { $0.appearance.selectionPillStyle },
                            set: { $0.appearance.selectionPillStyle = $1 }
                        )) {
                            ForEach(selectionPillStyles, id: \.self) { style in
                                Text(pillLabel(style)).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                } else {
                    squirrelSkinSection(appearance: appearance)
                }

                Section("布局与排版") {
                    Picker("候选窗形态", selection: SettingsConfigBridge.binding(
                        get: { $0.appearance.layoutMode },
                        set: { $0.appearance.layoutMode = $1 }
                    )) {
                        ForEach(layoutModes, id: \.self) { mode in
                            Text(layoutLabel(mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("编码串 (Preedit) 显示", selection: SettingsConfigBridge.binding(
                        get: { $0.appearance.preeditMode },
                        set: { $0.appearance.preeditMode = $1 }
                    )) {
                        ForEach(preeditModes, id: \.self) { mode in
                            Text(preeditLabel(mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("排布密度", selection: SettingsConfigBridge.binding(
                        get: { $0.appearance.density },
                        set: { $0.appearance.density = $1 }
                    )) {
                        ForEach(densities, id: \.self) { density in
                            Text(densityLabel(density)).tag(density)
                        }
                    }
                    .pickerStyle(.segmented)

                    LabeledContent("候选词字号") {
                        HStack(spacing: 12) {
                            Slider(
                                value: SettingsConfigBridge.binding(
                                    get: { $0.appearance.fontSize },
                                    set: { config, newValue in
                                        config.appearance.fontSize = newValue
                                        if config.appearance.themeSourceMode == .squirrelSkin,
                                           config.appearance.activeSquirrelScheme?.fontPoint != nil {
                                            config.appearance.activeSquirrelScheme?.fontPoint = newValue
                                        }
                                    }
                                ),
                                in: 13...20,
                                step: 1
                            )
                            Text("\(Int(appearance.fontSize)) pt")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                    }

                    LabeledContent("面板圆角半径") {
                        HStack(spacing: 12) {
                            Slider(
                                value: SettingsConfigBridge.binding(
                                    get: { $0.appearance.cornerRadius },
                                    set: { config, newValue in
                                        config.appearance.cornerRadius = newValue
                                        if config.appearance.themeSourceMode == .squirrelSkin,
                                           config.appearance.activeSquirrelScheme?.cornerRadius != nil {
                                            config.appearance.activeSquirrelScheme?.cornerRadius = newValue
                                        }
                                    }
                                ),
                                in: 8...24,
                                step: 1
                            )
                            Text("\(Int(appearance.cornerRadius)) pt")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                }

                Section("动效与状态胶囊") {
                    Toggle("启用光标旁状态小胶囊 (Status HUD)", isOn: SettingsConfigBridge.binding(
                        get: { $0.statusHudEnabled },
                        set: { $0.statusHudEnabled = $1 }
                    ))

                    Toggle("启用 CoreAnimation 弹簧微动效", isOn: SettingsConfigBridge.binding(
                        get: { $0.springMotionEnabled },
                        set: { $0.springMotionEnabled = $1 }
                    ))

                    Text("当系统辅助功能开启“减弱动态效果”时，RimeGlass 会自动跳过弹簧过渡以确保即时响应。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    HStack {
                        Spacer()
                        Button("恢复默认外观设置") {
                            resetAppearanceDefaults()
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .onAppear {
            syncInitialSquirrelEditor(from: appearance)
        }
    }

    @ViewBuilder
    private func previewHeader(appearance: AppearanceConfiguration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label("实时候选窗预览", systemImage: "macwindow")
                    .font(.headline)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Picker("预览背景", selection: $previewBackdropStyle) {
                    ForEach(PreviewBackdropStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 196)

                Text(previewSummary(for: appearance))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary.opacity(0.6), in: Capsule())
            }

            LiveGlassPreviewRepresentable(
                appearance: appearance,
                backdropStyle: previewBackdropStyle
            )
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func squirrelSkinSection(appearance: AppearanceConfiguration) -> some View {
        let presetColumns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]

        Section("Squirrel 皮肤兼容") {
            VStack(alignment: .leading, spacing: 8) {
                Text("内置精选预设")
                    .font(.subheadline.weight(.medium))

                LazyVGrid(columns: presetColumns, spacing: 8) {
                    ForEach(SquirrelSkinPreset.builtInPresets) { preset in
                        let isSelected = appearance.activeSquirrelScheme?.identifier == preset.id
                        let buttonTint: Color? = isSelected ? .accentColor : nil
                        Button {
                            applyPreset(preset)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(.callout.weight(.medium))
                                Text(preset.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 4)
                        }
                        .buttonStyle(.bordered)
                        .tint(buttonTint)
                    }
                }
            }

            Picker("玻璃混合模式", selection: SettingsConfigBridge.binding(
                get: { $0.appearance.squirrelBlendMode },
                set: { $0.appearance.squirrelBlendMode = $1 }
            )) {
                ForEach(blendModes, id: \.self) { mode in
                    Text(blendModeLabel(mode)).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if let scheme = appearance.activeSquirrelScheme {
                HStack(spacing: 10) {
                    Text("当前生效：\(scheme.name)")
                        .font(.subheadline.weight(.medium))
                    Text("\(scheme.colorFormat.rawValue.uppercased()) · \(scheme.colorSpace.rawValue)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    colorSwatch(scheme.backColor, title: "底色")
                    colorSwatch(scheme.hilitedCandidateBackColor, title: "高亮")
                    colorSwatch(scheme.candidateTextColor, title: "文字")
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Squirrel YAML 皮肤片段（支持 color_format: abgr / argb / rgba）")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Button("解析并应用皮肤") {
                        parseAndApplyYaml()
                    }
                    .buttonStyle(.borderedProminent)
                }

                TextEditor(text: $yamlInput)
                    .font(.system(.callout, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(height: 165)
                    .padding(6)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                    )

                if let feedback = parseFeedback {
                    Label(feedback.message, systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(feedback.isError ? Color.orange : Color.green)
                }
            }
        }
    }

    @ViewBuilder
    private func colorSwatch(_ rgba: RGBAColor?, title: String) -> some View {
        if let rgba {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(red: rgba.r, green: rgba.g, blue: rgba.b, opacity: max(rgba.a, 0.25)))
                    .frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var themeModeBinding: Binding<ThemeSourceMode> {
        Binding(
            get: {
                MainActor.assumeIsolated {
                    SettingsConfigBridge.currentConfig.appearance.themeSourceMode
                }
            },
            set: { newMode in
                MainActor.assumeIsolated {
                    SettingsConfigBridge.update { config in
                        config.appearance.themeSourceMode = newMode
                        if newMode == .squirrelSkin && config.appearance.activeSquirrelScheme == nil {
                            let defaultPreset = SquirrelSkinPreset.builtInPresets[0]
                            config.appearance.activeSquirrelScheme = SquirrelSkinParser.parse(
                                yaml: defaultPreset.yaml,
                                identifier: defaultPreset.id
                            )
                        }
                    }
                }
            }
        )
    }

    private func syncInitialSquirrelEditor(from appearance: AppearanceConfiguration) {
        if let active = appearance.activeSquirrelScheme,
           let matched = SquirrelSkinPreset.builtInPresets.first(where: { $0.id == active.identifier }) {
            selectedPresetID = matched.id
            yamlInput = matched.yaml
        }
    }

    private func applyPreset(_ preset: SquirrelSkinPreset) {
        selectedPresetID = preset.id
        yamlInput = preset.yaml
        let parsed = SquirrelSkinParser.parse(yaml: preset.yaml, identifier: preset.id)
        SettingsConfigBridge.update { config in
            config.appearance.themeSourceMode = .squirrelSkin
            config.appearance.activeSquirrelScheme = parsed
            if let radius = parsed.cornerRadius {
                config.appearance.cornerRadius = min(max(radius, 8), 24)
            }
        }
        parseFeedback = (false, "已切换并应用内置皮肤「\(parsed.name)」。")
    }

    private func parseAndApplyYaml() {
        let trimmed = yamlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            parseFeedback = (true, "请输入 Squirrel YAML 皮肤配置后再应用。")
            return
        }

        let scheme = SquirrelSkinParser.parse(yaml: trimmed, identifier: "custom")
        let hasColorInfo = scheme.backColor != nil
            || scheme.candidateTextColor != nil
            || scheme.hilitedCandidateBackColor != nil
            || scheme.textColor != nil

        guard hasColorInfo else {
            parseFeedback = (true, "未检测到有效的颜色字段（如 back_color、candidate_text_color 等），请检查 YAML 语法。")
            return
        }

        SettingsConfigBridge.update { config in
            config.appearance.themeSourceMode = .squirrelSkin
            config.appearance.activeSquirrelScheme = scheme
            if let radius = scheme.cornerRadius {
                config.appearance.cornerRadius = min(max(radius, 8), 24)
            }
            if let fontPoint = scheme.fontPoint {
                config.appearance.fontSize = min(max(fontPoint, 13), 20)
            }
        }
        parseFeedback = (false, "已解析并应用「\(scheme.name)」（\(scheme.colorFormat.rawValue.uppercased()) · \(scheme.colorSpace.rawValue)）。")
    }

    private func resetAppearanceDefaults() {
        SettingsConfigBridge.update { config in
            config.appearance = .default
            config.statusHudEnabled = FrontendConfig.default.statusHudEnabled
            config.springMotionEnabled = FrontendConfig.default.springMotionEnabled
        }
        parseFeedback = nil
    }

    private func previewSummary(for appearance: AppearanceConfiguration) -> String {
        let sourceText = appearance.themeSourceMode == .nativeLiquidGlass
            ? "原生 Liquid Glass · \(materialLabel(appearance.glassMaterialStyle))"
            : "Squirrel · \(appearance.activeSquirrelScheme?.name ?? "默认")"
        return "\(sourceText) · \(layoutLabel(appearance.layoutMode)) · \(preeditLabel(appearance.preeditMode))"
    }

    private func themeModeLabel(_ mode: ThemeSourceMode) -> String {
        switch mode {
        case .nativeLiquidGlass: "原生自适应 Liquid Glass"
        case .squirrelSkin: "Squirrel 皮肤兼容"
        }
    }

    private func materialLabel(_ style: GlassMaterialStyle) -> String {
        switch style {
        case .regular: "Regular"
        case .clear: "Clear"
        }
    }

    private func tintLabel(_ preset: GlassTintPreset) -> String {
        switch preset {
        case .adaptive: "自适应"
        case .accent: "强调蓝"
        case .teal: "冰川青"
        case .amber: "暖琥珀"
        }
    }

    private func pillLabel(_ style: SelectionPillStyle) -> String {
        switch style {
        case .glass: "高光玻璃"
        case .accent: "系统强调色"
        }
    }

    private func layoutLabel(_ mode: CandidateLayoutMode) -> String {
        switch mode {
        case .horizontal: "横向胶囊"
        case .vertical: "纵向列表"
        }
    }

    private func preeditLabel(_ mode: PreeditDisplayMode) -> String {
        switch mode {
        case .inline: "行内嵌入"
        case .panel: "窗内顶栏"
        }
    }

    private func densityLabel(_ density: DensityPreset) -> String {
        switch density {
        case .compact: "紧凑"
        case .standard: "标准"
        case .relaxed: "宽松"
        }
    }

    private func blendModeLabel(_ mode: SquirrelGlassBlendMode) -> String {
        switch mode {
        case .glassTint: "玻璃融色模式"
        case .faithful: "忠实还原模式"
        }
    }
}
