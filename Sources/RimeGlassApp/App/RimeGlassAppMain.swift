import Carbon
import Cocoa
import Foundation
import InputMethodKit

@MainActor
@main
enum RimeGlassLauncher {
    static func main() {
        handleCLIArgumentsIfNeeded()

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

    private static func handleCLIArgumentsIfNeeded() {
        let args = Set(CommandLine.arguments.dropFirst())
        guard !args.isEmpty else { return }

        if args.contains("--version") {
            let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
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
            let sources = matchingInputSources(bundleIdentifier: bundleIdentifier)
            var lastError: OSStatus = registerStatus == noErr ? noErr : registerStatus
            for source in sources {
                let status = TISEnableInputSource(source)
                if status != noErr {
                    lastError = status
                }
            }
            if lastError == noErr && !sources.isEmpty {
                print("Enabled \(sources.count) RimeGlass input source(s).")
                Foundation.exit(0)
            } else {
                fputs("Failed to enable input source(s) (\(sources.count) found): OSStatus \(lastError)\n", stderr)
                Foundation.exit(1)
            }
        }

        if args.contains("--disable-input-source") {
            let sources = matchingInputSources(bundleIdentifier: bundleIdentifier)
            var lastError: OSStatus = noErr
            for source in sources {
                let status = TISDisableInputSource(source)
                if status != noErr {
                    lastError = status
                }
            }
            if lastError == noErr {
                print("Disabled \(sources.count) RimeGlass input source(s).")
                Foundation.exit(0)
            } else {
                fputs("Failed to disable input source(s): OSStatus \(lastError)\n", stderr)
                Foundation.exit(1)
            }
        }
    }

    private static func matchingInputSources(bundleIdentifier: String) -> [TISInputSource] {
        let filter = [kTISPropertyBundleID as String: bundleIdentifier] as CFDictionary
        guard let cfArray = TISCreateInputSourceList(filter, true)?.takeRetainedValue() else {
            return []
        }

        var result: [TISInputSource] = []
        let count = CFArrayGetCount(cfArray)
        result.reserveCapacity(count)
        for index in 0..<count {
            if let rawPointer = CFArrayGetValueAtIndex(cfArray, index) {
                let source = Unmanaged<TISInputSource>.fromOpaque(rawPointer).takeUnretainedValue()
                result.append(source)
            }
        }
        return result
    }
}
