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
        newWindow.setContentSize(NSSize(width: 880, height: 640))
        newWindow.minSize = NSSize(width: 740, height: 520)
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
    @State private var selection: SettingsSection? = .appearance

    var body: some View {
        let activeSection = selection ?? .appearance

        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.symbolName)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 185, ideal: 210, max: 250)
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
}
