import Cocoa
import RimeGlassCore
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private var hostingController: NSHostingController<SettingsRootView>?

    func show() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }

        let rootView = SettingsRootView()
        let controller = NSHostingController(rootView: rootView)
        let newWindow = NSWindow(contentViewController: controller)
        newWindow.title = "RimeGlass 偏好设置"
        newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        newWindow.toolbarStyle = .unified
        newWindow.setContentSize(
            NSSize(
                width: LiquidGlassTokens.Window.settingsWidth,
                height: LiquidGlassTokens.Window.settingsHeight
            )
        )
        newWindow.minSize = NSSize(
            width: LiquidGlassTokens.Window.settingsMinWidth,
            height: LiquidGlassTokens.Window.settingsMinHeight
        )
        newWindow.center()
        newWindow.delegate = self

        self.hostingController = controller
        self.window = newWindow

        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        // Release SwiftUI window hierarchy on close to keep background IME memory footprint minimal
        window = nil
        hostingController = nil
    }
}

private enum SettingsSection: String, CaseIterable, Identifiable {
    case appearance = "外观与材质"
    case schemas = "方案与词库"
    case ergonomics = "习惯与快捷键"
    case appRules = "应用规则"
    case sync = "同步与更新"

    var id: String { rawValue }
    var symbolName: String {
        switch self {
        case .appearance: "sparkles.rectangle.stack"
        case .schemas: "character.book.closed"
        case .ergonomics: "keyboard"
        case .appRules: "app.badge.checkmark"
        case .sync: "arrow.triangle.2.circlepath"
        }
    }
}

@MainActor
struct SettingsRootView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var selection: SettingsSection? = .appearance

    var body: some View {
        let activeSection = selection ?? .appearance

        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.symbolName)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(
                min: LiquidGlassTokens.Window.sidebarMinWidth,
                ideal: LiquidGlassTokens.Window.sidebarIdealWidth,
                max: LiquidGlassTokens.Window.sidebarMaxWidth
            )
            .safeAreaInset(edge: .bottom) {
                sidebarStatusCard
                    .padding(.horizontal, LiquidGlassTokens.Space.s2_5)
                    .padding(.bottom, LiquidGlassTokens.Space.s2_5)
            }
        } detail: {
            detailView(for: activeSection)
                .navigationTitle(activeSection.rawValue)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func detailView(for section: SettingsSection) -> some View {
        switch section {
        case .appearance:
            AppearanceSettingsView()
        case .schemas:
            SchemaAndModelsSettingsView()
        case .ergonomics:
            ErgonomicsSettingsView()
        case .appRules:
            AppRulesSettingsView()
        case .sync:
            SyncAndAboutSettingsView()
        }
    }

    @ViewBuilder
    private var sidebarStatusCard: some View {
        let appearance = SettingsConfigBridge.currentConfig.appearance
        // Strictly concentric with macOS 26 window outer radius (radius.xl3 24 - inset 10 = radius.lg 14)
        let cardShape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.lg, style: .continuous)

        let cardBody = Button {
            selection = .sync
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(LiquidGlassTokens.Accent.emerald)
                        .frame(width: LiquidGlassTokens.IconSize.dot, height: LiquidGlassTokens.IconSize.dot)
                        .shadow(color: LiquidGlassTokens.Accent.emerald.opacity(0.65), radius: 3)

                    Text("璃韵 RimeGlass")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("v\(shortVersionText)")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(sidebarSubtitle(for: appearance))
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(cardShape)
        }
        .buttonStyle(.plain)

        Group {
            if reduceTransparency {
                cardBody
                    .background(
                        colorScheme == .dark ? Color.black.opacity(0.40) : Color(nsColor: .controlBackgroundColor),
                        in: cardShape
                    )
            } else {
                cardBody
                    .glassEffect(.regular.interactive(), in: cardShape)
            }
        }
        .overlay {
            if contrast == .increased || reduceTransparency {
                cardShape.strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.22),
                    lineWidth: 0.5
                )
            }
        }
    }

    private var shortVersionText: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.3"
    }

    private func sidebarSubtitle(for appearance: AppearanceConfiguration) -> String {
        let layout = appearance.layoutMode == .horizontal ? "横向胶囊" : "纵向列表"
        if appearance.themeSourceMode == .squirrelSkin {
            return "Squirrel · \(appearance.activeSquirrelScheme?.name ?? "默认") · \(layout)"
        }
        let material = appearance.glassMaterialStyle == .clear ? "Clear 晶透" : "Regular 折射"
        return "\(material) · \(layout)"
    }
}
