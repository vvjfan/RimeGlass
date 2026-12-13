import Carbon
import Cocoa
import Foundation
import InputMethodKit

@MainActor
@main
enum RimeGlassLauncher {
    private static let primaryInputModeID = "dev.rimeglass.inputmethod.RimeGlass.Hans"

    static func main() {
        handleCLIArgumentsIfNeeded()

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        if let sharedSupportPath = Bundle.main.sharedSupportPath {
            FileManager.default.changeCurrentDirectoryPath(sharedSupportPath)
        }

        let delegate = AppDelegate()
        app.delegate = delegate

        let connectionName = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String ?? "RimeGlass_Connection"
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "dev.rimeglass.inputmethod.RimeGlass"
        let server = IMKServer(name: connectionName, bundleIdentifier: bundleIdentifier)

        withExtendedLifetime(server) {
            app.run()
        }
    }

    private static func handleCLIArgumentsIfNeeded() {
        let args = Set(CommandLine.arguments.dropFirst())
        guard !args.isEmpty else { return }

        if args.contains("--version") {
            let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.1"
            let buildVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
            print("RimeGlass \(shortVersion) (\(buildVersion))")
            Foundation.exit(0)
        }

        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "dev.rimeglass.inputmethod.RimeGlass"

        if args.contains("--register-input-source") {
            let status = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
            if status == noErr {
                print("Registered input source: \(Bundle.main.bundleURL.path)")
                Foundation.exit(0)
            } else {
                fputs("Failed to register input source (\(Bundle.main.bundleURL.path)): OSStatus \(status)\n", stderr)
                Foundation.exit(1)
            }
        }

        if args.contains("--enable-input-source") {
            let registerStatus = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
            let sources = allInputSourcesByID()
            if let primary = sources[primaryInputModeID] {
                if isInputSourceEnabled(primary) {
                    print("Input source already enabled: \(primaryInputModeID)")
                    Foundation.exit(0)
                }
                let enableStatus = TISEnableInputSource(primary)
                if enableStatus == noErr {
                    print("Enabled RimeGlass input source: \(primaryInputModeID)")
                    Foundation.exit(0)
                } else {
                    fputs("Failed to enable \(primaryInputModeID): OSStatus \(enableStatus)\n", stderr)
                    Foundation.exit(1)
                }
            }

            let matching = sources.filter { $0.key == primaryInputModeID || $0.key.hasPrefix(bundleIdentifier) }
            if matching.isEmpty {
                fputs("Failed to locate RimeGlass input source after registration (register OSStatus \(registerStatus))\n", stderr)
                Foundation.exit(1)
            }
            var lastError: OSStatus = registerStatus == noErr ? noErr : registerStatus
            for (modeID, source) in matching where !isInputSourceEnabled(source) {
                let status = TISEnableInputSource(source)
                if status != noErr {
                    lastError = status
                } else {
                    print("Enabled RimeGlass input source: \(modeID)")
                }
            }
            Foundation.exit(lastError == noErr ? 0 : 1)
        }

        if args.contains("--disable-input-source") {
            let sources = allInputSourcesByID()
            let matching = sources.filter { $0.key == primaryInputModeID || $0.key.hasPrefix(bundleIdentifier) }
            var lastError: OSStatus = noErr
            for (modeID, source) in matching where isInputSourceEnabled(source) {
                let status = TISDisableInputSource(source)
                if status != noErr {
                    lastError = status
                } else {
                    print("Disabled RimeGlass input source: \(modeID)")
                }
            }
            Foundation.exit(lastError == noErr ? 0 : 1)
        }
    }

    private static func allInputSourcesByID() -> [String: TISInputSource] {
        guard let cfArray = TISCreateInputSourceList(nil, true)?.takeRetainedValue() else {
            return [:]
        }

        var map: [String: TISInputSource] = [:]
        let count = CFArrayGetCount(cfArray)
        map.reserveCapacity(count)
        for index in 0..<count {
            guard let rawPointer = CFArrayGetValueAtIndex(cfArray, index) else { continue }
            let source = Unmanaged<TISInputSource>.fromOpaque(rawPointer).takeUnretainedValue()
            guard let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { continue }
            let sourceID = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
            map[sourceID] = source
        }
        return map
    }

    private static func isInputSourceEnabled(_ source: TISInputSource) -> Bool {
        guard let enabledPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled) else {
            return false
        }
        let enabledRef = Unmanaged<CFBoolean>.fromOpaque(enabledPtr).takeUnretainedValue()
        return CFBooleanGetValue(enabledRef)
    }
}
