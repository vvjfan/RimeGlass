import Cocoa
import InputMethodKit

@MainActor
@main
enum RimeGlassLauncher {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate

        let connectionName = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String ?? "RimeGlass_Connection"
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "dev.rimeglass.inputmethod.RimeGlass"
        let server = IMKServer(name: connectionName, bundleIdentifier: bundleIdentifier)

        withExtendedLifetime(server) {
            app.run()
        }
    }
}
