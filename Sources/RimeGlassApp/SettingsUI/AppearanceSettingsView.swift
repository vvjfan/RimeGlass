import RimeGlassCore
import SwiftUI

@MainActor
struct AppearanceSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPresetID: String = SquirrelSkinPreset.builtInPresets[0].id
    @State private var yamlInput: String = SquirrelSkinPreset.builtInPresets[0].yaml
    @State private var parseFeedback: (isError: Bool, message: String)?
    @State private var previewBackdropStyle: PreviewBackdropStyle = .whiteDocument

    private let themeModes: [ThemeSourceMode] = [.nativeLiquidGlass, .squirrelSkin]
    private let tintPresets: [GlassTintPreset] = [.adaptive, .accent, .teal, .amber]
    private let densities: [DensityPreset] = [.compact, .standard, .relaxed]

    var body: some View {
        let config = SettingsConfigBridge.currentConfig
        let appearance = config.appearance

        VStack(spacing: 0) {
            previewHeader(appearance: appearance)
                .padding(.horizontal, LiquidGlassTokens.Space.s5)
                .padding(.top, LiquidGlassTokens.Space.s3)
                .padding(.bottom, LiquidGlassTokens.Space.s3)
                .background(.bar)

            LiquidGlassHairlineDivider()

            ScrollView {
                VStack(spacing: LiquidGlassTokens.Space.s4) {
                    themeAndMaterialCard(appearance: appearance)
                    layoutAndTypographyCard(appearance: appearance)
                    motionAndAccessibilityCard(config: config, appearance: appearance)
                }
                .frame(maxWidth: LiquidGlassTokens.Window.contentMaxWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, LiquidGlassTokens.Space.s5)
                .padding(.vertical, LiquidGlassTokens.Space.s4)
            }
        }
        .onAppear {
            syncInitialSquirrelEditor(from: appearance)
        }
    }

    // MARK: - Live Preview Stage

    @ViewBuilder
    private func previewHeader(appearance: AppearanceConfiguration) -> some View {
        VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2) {
            HStack(spacing: LiquidGlassTokens.Space.s2) {
                Label("实时候选窗预览", systemImage: "macwindow")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)

                LiquidGlassStatusPill(
                    previewSummary(for: appearance),
                    dotColor: previewDotColor(for: appearance)
                )

                Spacer(minLength: LiquidGlassTokens.Space.s2)

                LiquidGlassGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(PreviewBackdropStyle.allCases) { style in
                            backdropChip(style: style)
                        }
                    }
                }
            }

            LiveGlassPreviewRepresentable(
                appearance: appearance,
                backdropStyle: previewBackdropStyle
            )
            .frame(maxWidth: .infinity)

            Text("点击预览候选词可实时体验弹簧选区移动；切换「浅色壁纸 / 深色桌面」可直观对比 Clear 与 Regular 的边缘折射。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func backdropChip(style: PreviewBackdropStyle) -> some View {
        let isSelected = previewBackdropStyle == style
        let shape = Capsule(style: .continuous)

        let label = Button {
            previewBackdropStyle = style
        } label: {
            Text(style.rawValue)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .padding(.horizontal, 10)
                .frame(height: LiquidGlassTokens.ControlHeight.sm)
                .contentShape(shape)
        }
        .buttonStyle(.plain)

        Group {
            if reduceTransparency {
                label
                    .background(
                        isSelected
                            ? LiquidGlassTokens.Accent.blue.opacity(0.22)
                            : Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06),
                        in: shape
                    )
            } else if isSelected {
                label
                    .glassEffect(.regular.tint(LiquidGlassTokens.Accent.blue.opacity(0.26)).interactive(true), in: shape)
            } else {
                label
                    .glassEffect(.regular.interactive(true), in: shape)
            }
        }
        .overlay {
            if isSelected {
                shape.strokeBorder(LiquidGlassTokens.Accent.blue.opacity(0.65), lineWidth: 0.75)
            } else if contrast == .increased {
                shape.strokeBorder(Color.primary.opacity(0.24), lineWidth: 0.5)
            }
        }
    }

    // MARK: - Card 1: Theme & Liquid Glass Material

    @ViewBuilder
    private func themeAndMaterialCard(appearance: AppearanceConfiguration) -> some View {
        LiquidGlassSectionCard("主题来源与 Liquid Glass 材质", systemImage: "sparkles.rectangle.stack") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                HStack {
                    Text("外观模式")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("外观模式", selection: themeModeBinding) {
                        ForEach(themeModes, id: \.self) { mode in
                            Text(themeModeLabel(mode)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 280)
                }

                LiquidGlassHairlineDivider()

                if appearance.themeSourceMode == .nativeLiquidGlass {
                    VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                        Text("玻璃材质风格")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        HStack(spacing: LiquidGlassTokens.Space.s3) {
                            VisualChoiceTile(
                                title: "Regular 常规折射",
                                subtitle: "柔和磨砂，纯白底对比稳定",
                                isSelected: appearance.glassMaterialStyle == .regular
                            ) {
                                SettingsConfigBridge.update { $0.appearance.glassMaterialStyle = .regular }
                            } preview: {
                                materialThumbnailPreview(isClear: false)
                            }

                            VisualChoiceTile(
                                title: "Clear 清透晶格",
                                subtitle: "极高通透，锐利高光轮廓",
                                isSelected: appearance.glassMaterialStyle == .clear
                            ) {
                                SettingsConfigBridge.update { $0.appearance.glassMaterialStyle = .clear }
                            } preview: {
                                materialThumbnailPreview(isClear: true)
                            }
                        }

                        LiquidGlassHairlineDivider()

                        Text("选中高亮胶囊")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        HStack(spacing: LiquidGlassTokens.Space.s3) {
                            VisualChoiceTile(
                                title: "高光玻璃",
                                subtitle: "浮凸珠光边与接触投影",
                                isSelected: appearance.selectionPillStyle == .glass
                            ) {
                                SettingsConfigBridge.update { $0.appearance.selectionPillStyle = .glass }
                            } preview: {
                                selectionPillThumbnailPreview(isAccent: false)
                            }

                            VisualChoiceTile(
                                title: "系统强调色",
                                subtitle: "随 macOS 主题色高亮焦点",
                                isSelected: appearance.selectionPillStyle == .accent
                            ) {
                                SettingsConfigBridge.update { $0.appearance.selectionPillStyle = .accent }
                            } preview: {
                                selectionPillThumbnailPreview(isAccent: true)
                            }
                        }

                        LiquidGlassHairlineDivider()

                        HStack(spacing: LiquidGlassTokens.Space.s2) {
                            Text("玻璃色调 (Tint)")
                                .font(.system(size: 13, weight: .medium))

                            Spacer()

                            LiquidGlassGroup(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                                HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                                    ForEach(tintPresets, id: \.self) { preset in
                                        tintSwatchButton(preset: preset, current: appearance.tintPreset)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    squirrelSkinContent(appearance: appearance)
                }
            }
        }
    }

    @ViewBuilder
    private func tintSwatchButton(preset: GlassTintPreset, current: GlassTintPreset) -> some View {
        let isSelected = preset == current
        let shape = Capsule(style: .continuous)
        let dotColor = tintDotColor(preset)

        let button = Button {
            SettingsConfigBridge.update { $0.appearance.tintPreset = preset }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                Text(tintLabel(preset))
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: LiquidGlassTokens.ControlHeight.sm)
            .contentShape(shape)
        }
        .buttonStyle(.plain)

        Group {
            if reduceTransparency {
                button
                    .background(
                        isSelected
                            ? dotColor.opacity(0.24)
                            : Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06),
                        in: shape
                    )
            } else if isSelected {
                button
                    .glassEffect(.regular.tint(dotColor.opacity(0.28)).interactive(true), in: shape)
            } else {
                button
                    .glassEffect(.regular.interactive(true), in: shape)
            }
        }
        .overlay {
            if isSelected {
                shape.strokeBorder(LiquidGlassTokens.Accent.blue.opacity(0.70), lineWidth: 1.0)
            } else if contrast == .increased {
                shape.strokeBorder(Color.primary.opacity(0.24), lineWidth: 0.5)
            }
        }
    }

    // MARK: - Card 2: Layout & Typography

    @ViewBuilder
    private func layoutAndTypographyCard(appearance: AppearanceConfiguration) -> some View {
        let inset: CGFloat = switch appearance.density {
        case .compact: 4
        case .standard: 6
        case .relaxed: 8
        }
        let concentricInner = max(6, min(Int(appearance.cornerRadius - inset), 16))

        LiquidGlassSectionCard("候选窗形态与排版", systemImage: "rectangle.3.group") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                HStack(spacing: LiquidGlassTokens.Space.s3) {
                    VisualChoiceTile(
                        title: "横向胶囊",
                        subtitle: "贴合游标的流线单行",
                        isSelected: appearance.layoutMode == .horizontal
                    ) {
                        SettingsConfigBridge.update { $0.appearance.layoutMode = .horizontal }
                    } preview: {
                        layoutThumbnailPreview(isVertical: false)
                    }

                    VisualChoiceTile(
                        title: "纵向列表",
                        subtitle: "右对齐拼音注释与长词",
                        isSelected: appearance.layoutMode == .vertical
                    ) {
                        SettingsConfigBridge.update { $0.appearance.layoutMode = .vertical }
                    } preview: {
                        layoutThumbnailPreview(isVertical: true)
                    }
                }

                LiquidGlassHairlineDivider()

                Text("编码串 (Preedit) 显示")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: LiquidGlassTokens.Space.s3) {
                    VisualChoiceTile(
                        title: "行内嵌入",
                        subtitle: "编码留驻宿主输入框内",
                        isSelected: appearance.preeditMode == .inline
                    ) {
                        SettingsConfigBridge.update { $0.appearance.preeditMode = .inline }
                    } preview: {
                        preeditThumbnailPreview(isPanel: false)
                    }

                    VisualChoiceTile(
                        title: "窗内顶栏",
                        subtitle: "随候选窗统一玻璃顶栏呈现",
                        isSelected: appearance.preeditMode == .panel
                    ) {
                        SettingsConfigBridge.update { $0.appearance.preeditMode = .panel }
                    } preview: {
                        preeditThumbnailPreview(isPanel: true)
                    }
                }

                LiquidGlassHairlineDivider()

                HStack {
                    Text("排布密度")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("排布密度", selection: SettingsConfigBridge.binding(
                        get: { $0.appearance.density },
                        set: { $0.appearance.density = $1 }
                    )) {
                        ForEach(densities, id: \.self) { density in
                            Text(densityLabel(density)).tag(density)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }

                LiquidGlassHairlineDivider()

                HStack(spacing: LiquidGlassTokens.Space.s3) {
                    Text("候选词字号")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 96, alignment: .leading)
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
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: LiquidGlassTokens.Space.s3) {
                        Text("面板圆角半径")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 96, alignment: .leading)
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
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 48, alignment: .trailing)
                    }

                    Text("遵循同心圆弧律：外框 \(Int(appearance.cornerRadius)) pt → 内部选中胶囊自动收敛为 \(concentricInner) pt。")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Card 3: Motion & Accessibility

    @ViewBuilder
    private func motionAndAccessibilityCard(config: FrontendConfig, appearance: AppearanceConfiguration) -> some View {
        LiquidGlassSectionCard("动效与无障碍渲染") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                Toggle("启用光标旁状态小胶囊 (Status HUD)", isOn: SettingsConfigBridge.binding(
                    get: { $0.statusHudEnabled },
                    set: { $0.statusHudEnabled = $1 }
                ))
                .font(.system(size: 13, weight: .medium))

                LiquidGlassHairlineDivider()

                Toggle("启用 CoreAnimation 弹簧微动效", isOn: SettingsConfigBridge.binding(
                    get: { $0.springMotionEnabled },
                    set: { $0.springMotionEnabled = $1 }
                ))
                .font(.system(size: 13, weight: .medium))

                LiquidGlassHairlineDivider()

                HStack(spacing: LiquidGlassTokens.Space.s2) {
                    LiquidGlassStatusPill(accessibilityStatusText, dotColor: accessibilityDotColor)
                    Spacer()
                    LiquidGlassGroup {
                        Button("恢复默认外观设置") {
                            resetAppearanceDefaults()
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                    }
                }
            }
        }
    }

    // MARK: - Squirrel Skin Subview

    @ViewBuilder
    private func squirrelSkinContent(appearance: AppearanceConfiguration) -> some View {
        let presetColumns = [
            GridItem(.flexible(), spacing: LiquidGlassTokens.Space.s2_5),
            GridItem(.flexible(), spacing: LiquidGlassTokens.Space.s2_5)
        ]

        VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
            Text("内置精选预设")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: presetColumns, spacing: LiquidGlassTokens.Space.s2_5) {
                ForEach(SquirrelSkinPreset.builtInPresets) { preset in
                    let isSelected = appearance.activeSquirrelScheme?.identifier == preset.id
                    let cardShape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.md, style: .continuous)

                    Button {
                        applyPreset(preset)
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(preset.title)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if isSelected {
                                        LiquidGlassMicroBadge("使用中")
                                    }
                                }
                                Text(preset.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            presetMiniDots(preset)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isSelected ? LiquidGlassTokens.Accent.blue.opacity(0.10) : Color.primary.opacity(0.03),
                            in: cardShape
                        )
                        .overlay(
                            cardShape.strokeBorder(
                                isSelected ? LiquidGlassTokens.Accent.blue : Color.primary.opacity(0.10),
                                lineWidth: isSelected ? 1.5 : 0.5
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            LiquidGlassHairlineDivider()

            Text("玻璃混合模式")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            HStack(spacing: LiquidGlassTokens.Space.s3) {
                VisualChoiceTile(
                    title: "玻璃融色模式",
                    subtitle: "暗色皮肤分离绘制，通透不发浑",
                    isSelected: appearance.squirrelBlendMode == .glassTint
                ) {
                    SettingsConfigBridge.update { $0.appearance.squirrelBlendMode = .glassTint }
                } preview: {
                    materialThumbnailPreview(isClear: true)
                }

                VisualChoiceTile(
                    title: "忠实还原模式",
                    subtitle: "按原配色不透明度 1:1 渲染",
                    isSelected: appearance.squirrelBlendMode == .faithful
                ) {
                    SettingsConfigBridge.update { $0.appearance.squirrelBlendMode = .faithful }
                } preview: {
                    selectionPillThumbnailPreview(isAccent: true)
                }
            }

            if let scheme = appearance.activeSquirrelScheme {
                LiquidGlassHairlineDivider()

                HStack(spacing: 10) {
                    LiquidGlassStatusPill("当前：\(scheme.name)", dotColor: LiquidGlassTokens.Accent.emerald)
                    Text("\(scheme.colorFormat.rawValue.uppercased()) · \(scheme.colorSpace.rawValue)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    colorSwatch(scheme.backColor, title: "底色")
                    colorSwatch(scheme.hilitedCandidateBackColor, title: "高亮")
                    colorSwatch(scheme.candidateTextColor, title: "文字")
                }
            }

            LiquidGlassHairlineDivider()

            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2) {
                HStack {
                    Text("Squirrel YAML 皮肤片段（支持 abgr / argb / rgba）")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    LiquidGlassGroup {
                        Button("解析并应用皮肤") {
                            parseAndApplyYaml()
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.prominent))
                    }
                }

                let editorShape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.md, style: .continuous)
                TextEditor(text: $yamlInput)
                    .font(.system(size: 11.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(height: 150)
                    .padding(LiquidGlassTokens.Space.s2)
                    .background(Color.black.opacity(colorScheme == .dark ? 0.30 : 0.04), in: editorShape)
                    .overlay(
                        editorShape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.28 : 0.10), lineWidth: 0.5)
                    )

                if let feedback = parseFeedback {
                    Label(feedback.message, systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(feedback.isError ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald)
                }
            }
        }
    }

    // MARK: - Thumbnail Illustrations (Visual Choice Tiles)

    @ViewBuilder
    private func materialThumbnailPreview(isClear: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.42, blue: 0.88),
                    Color(red: 0.30, green: 0.78, blue: 0.94),
                    Color(red: 0.44, green: 0.32, blue: 0.86)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(LiquidGlassTokens.Accent.amber.opacity(0.60))
                .frame(width: 34, height: 34)
                .offset(x: 42, y: -10)

            let pillShape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            HStack(spacing: 5) {
                Text("1 璃")
                    .font(.system(size: 9, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isClear ? Color.white : .primary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        isClear ? Color.white.opacity(0.24) : Color.white.opacity(0.88),
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    )
                Text("2 韵")
                    .font(.system(size: 9))
                    .foregroundStyle(isClear ? Color.white.opacity(0.85) : Color.primary.opacity(0.70))
                Text("3 光")
                    .font(.system(size: 9))
                    .foregroundStyle(isClear ? Color.white.opacity(0.80) : Color.primary.opacity(0.65))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                isClear
                    ? LinearGradient(colors: [Color.black.opacity(0.32), Color.black.opacity(0.18)], startPoint: .top, endPoint: .bottom)
                    : LinearGradient(colors: [Color.white.opacity(0.82), Color.white.opacity(0.68)], startPoint: .top, endPoint: .bottom),
                in: pillShape
            )
            .overlay(
                pillShape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(isClear ? 0.65 : 0.90), Color.white.opacity(0.15)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            )
        }
    }

    @ViewBuilder
    private func selectionPillThumbnailPreview(isAccent: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [Color.primary.opacity(0.06), Color.primary.opacity(0.02)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            let pillShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            HStack(spacing: 6) {
                Text("1 璃韵")
                    .font(.system(size: 9.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isAccent ? .white : .primary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        isAccent ? LiquidGlassTokens.Accent.blue : Color.white.opacity(colorScheme == .dark ? 0.22 : 0.92),
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    )
                    .shadow(color: Color.black.opacity(0.14), radius: 2, y: 1)

                Text("2 理想")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: pillShape)
            .overlay(pillShape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    private func layoutThumbnailPreview(isVertical: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [LiquidGlassTokens.Accent.blue.opacity(0.14), LiquidGlassTokens.Accent.cyan.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if isVertical {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text("1 璃韵")
                            .font(.system(size: 8.5, weight: .semibold))
                        Spacer(minLength: 4)
                        Text("li yun")
                            .font(.system(size: 7.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(colorScheme == .dark ? 0.20 : 0.85), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                    Text("2 梨园")
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                }
                .frame(width: 96)
                .padding(5)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
            } else {
                HStack(spacing: 5) {
                    Text("1 璃韵")
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Color.white.opacity(colorScheme == .dark ? 0.20 : 0.88), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Text("2 梨园")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Text("3 理想")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
            }
        }
    }

    @ViewBuilder
    private func preeditThumbnailPreview(isPanel: Bool) -> some View {
        ZStack {
            Color.primary.opacity(0.04)

            if isPanel {
                VStack(alignment: .leading, spacing: 3) {
                    Text("li yun▏")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(LiquidGlassTokens.Accent.blue)
                        .padding(.horizontal, 6)
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 0.5)
                        .padding(.horizontal, 4)
                    HStack(spacing: 4) {
                        Text("1 璃韵")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text("2 梨园")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 6)
                }
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 2) {
                        Text("li yun")
                            .font(.system(size: 8, design: .monospaced))
                            .underline()
                        Rectangle()
                            .fill(LiquidGlassTokens.Accent.blue)
                            .frame(width: 1.5, height: 9)
                    }
                    HStack(spacing: 5) {
                        Text("1 璃韵")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text("2 梨园")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
                }
            }
        }
    }

    @ViewBuilder
    private func presetMiniDots(_ preset: SquirrelSkinPreset) -> some View {
        let parsed = SquirrelSkinParser.parse(yaml: preset.yaml, identifier: preset.id)
        HStack(spacing: -3) {
            swatchCircle(parsed.backColor)
            swatchCircle(parsed.hilitedCandidateBackColor)
            swatchCircle(parsed.candidateTextColor)
        }
    }

    @ViewBuilder
    private func swatchCircle(_ rgba: RGBAColor?) -> some View {
        if let rgba {
            Circle()
                .fill(Color(red: rgba.r, green: rgba.g, blue: rgba.b, opacity: max(rgba.a, 0.35)))
                .frame(width: 11, height: 11)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    private func colorSwatch(_ rgba: RGBAColor?, title: String) -> some View {
        if let rgba {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(red: rgba.r, green: rgba.g, blue: rgba.b, opacity: max(rgba.a, 0.25)))
                    .frame(width: 11, height: 11)
                    .overlay(Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
                Text(title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Helpers

    private var accessibilityStatusText: String {
        var flags: [String] = []
        if reduceTransparency { flags.append("降低透明度（实心回退）") }
        if contrast == .increased { flags.append("高对比度（锐利描边）") }
        if reduceMotion { flags.append("减弱动态（静态响应）") }
        return flags.isEmpty ? "原生 Liquid Glass 全效渲染中" : flags.joined(separator: " · ")
    }

    private var accessibilityDotColor: Color {
        reduceTransparency ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald
    }

    private func previewDotColor(for appearance: AppearanceConfiguration) -> Color {
        if appearance.themeSourceMode == .squirrelSkin {
            return LiquidGlassTokens.Accent.violet
        }
        return appearance.glassMaterialStyle == .clear ? LiquidGlassTokens.Accent.cyan : LiquidGlassTokens.Accent.blue
    }

    private func tintDotColor(_ preset: GlassTintPreset) -> Color {
        switch preset {
        case .adaptive: Color.primary.opacity(0.55)
        case .accent: LiquidGlassTokens.Accent.blue
        case .teal: LiquidGlassTokens.Accent.cyan
        case .amber: LiquidGlassTokens.Accent.amber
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
            ? "Liquid Glass · \(materialLabel(appearance.glassMaterialStyle))"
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
}
