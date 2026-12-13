import Foundation

public enum GlassMaterialStyle: String, Codable, Sendable, Equatable {
    case regular
    case clear
}

public enum GlassTintPreset: String, Codable, Sendable, Equatable {
    case adaptive
    case accent
    case teal
    case amber
}

public enum SelectionPillStyle: String, Codable, Sendable, Equatable {
    case glass
    case accent
}

public enum CandidateLayoutMode: String, Codable, Sendable, Equatable {
    case horizontal
    case vertical
}

public enum PreeditDisplayMode: String, Codable, Sendable, Equatable {
    case inline
    case panel
}

public enum DensityPreset: String, Codable, Sendable, Equatable {
    case compact
    case standard
    case relaxed
}

public enum ThemeSourceMode: String, Codable, Sendable, Equatable {
    case nativeLiquidGlass
    case squirrelSkin
}

public enum SquirrelGlassBlendMode: String, Codable, Sendable, Equatable {
    case glassTint
    case faithful
}

public struct AppearanceConfiguration: Codable, Sendable, Equatable {
    public var themeSourceMode: ThemeSourceMode
    public var glassMaterialStyle: GlassMaterialStyle
    public var tintPreset: GlassTintPreset
    public var selectionPillStyle: SelectionPillStyle
    public var layoutMode: CandidateLayoutMode
    public var preeditMode: PreeditDisplayMode
    public var density: DensityPreset
    public var fontSize: Double
    public var cornerRadius: Double
    public var squirrelBlendMode: SquirrelGlassBlendMode
    public var activeSquirrelScheme: SquirrelColorScheme?

    public static let `default` = AppearanceConfiguration(
        themeSourceMode: .nativeLiquidGlass,
        glassMaterialStyle: .regular,
        tintPreset: .adaptive,
        selectionPillStyle: .glass,
        layoutMode: .horizontal,
        preeditMode: .inline,
        density: .standard,
        fontSize: 16,
        cornerRadius: 18,
        squirrelBlendMode: .glassTint,
        activeSquirrelScheme: nil
    )

    public init(
        themeSourceMode: ThemeSourceMode = .nativeLiquidGlass,
        glassMaterialStyle: GlassMaterialStyle = .regular,
        tintPreset: GlassTintPreset = .adaptive,
        selectionPillStyle: SelectionPillStyle = .glass,
        layoutMode: CandidateLayoutMode = .horizontal,
        preeditMode: PreeditDisplayMode = .inline,
        density: DensityPreset = .standard,
        fontSize: Double = 16,
        cornerRadius: Double = 18,
        squirrelBlendMode: SquirrelGlassBlendMode = .glassTint,
        activeSquirrelScheme: SquirrelColorScheme? = nil
    ) {
        self.themeSourceMode = themeSourceMode
        self.glassMaterialStyle = glassMaterialStyle
        self.tintPreset = tintPreset
        self.selectionPillStyle = selectionPillStyle
        self.layoutMode = layoutMode
        self.preeditMode = preeditMode
        self.density = density
        self.fontSize = fontSize
        self.cornerRadius = cornerRadius
        self.squirrelBlendMode = squirrelBlendMode
        self.activeSquirrelScheme = activeSquirrelScheme
    }
}
