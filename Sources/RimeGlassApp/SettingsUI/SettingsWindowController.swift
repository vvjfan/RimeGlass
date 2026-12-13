import Cocoa
import SwiftUI
import RimeGlassCore

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private var hostingController: NSHostingController<SettingsRootView>?

    func show() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = SettingsRootView()
        let controller = NSHostingController(rootView: rootView)
        let newWindow = NSWindow(contentViewController: controller)
        newWindow.title = "RimeGlass 偏好设置"
        newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        newWindow.setContentSize(NSSize(width: 780, height: 540))
        newWindow.center()
        newWindow.delegate = self

        self.hostingController = controller
        self.window = newWindow

        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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
        case .appearance: return "sparkles.rectangle.stack"
        case .schemas: return "character.book.closed"
        case .ergonomics: return "keyboard"
        case .appRules: return "app.badge.checkmark"
        case .sync: return "arrow.triangle.2.circlepath"
        }
    }
}

struct SettingsRootView: View {
    @State private var selection: SettingsSection? = .appearance

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.symbolName)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(alignment: .leading, spacing: 14) {
                Text(selection?.rawValue ?? SettingsSection.appearance.rawValue)
                    .font(.title2.weight(.semibold))
                Text("RimeGlass（璃韵）macOS 26 原生 Liquid Glass 偏好设置窗口骨架已就绪。")
                    .foregroundStyle(.secondary)
                Text("独立用户数据目录：~/Library/Application Support/RimeGlass/Rime/")
                    .font(.footnote.monospaced())
                    .padding(10)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
