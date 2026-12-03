import AppKit
import ServiceManagement

enum Settings {
    private static let rootsKey = "scanRoots"
    private static let excludedKey = "excludedFolders"

    static var scanRoots: [String] {
        get { UserDefaults.standard.stringArray(forKey: rootsKey) ?? [NSHomeDirectory()] }
        set { UserDefaults.standard.set(newValue, forKey: rootsKey) }
    }

    static var excludedFolders: [String] {
        get { UserDefaults.standard.stringArray(forKey: excludedKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: excludedKey) }
    }

    static func isExcluded(_ path: String, by excluded: [String]) -> Bool {
        excluded.contains { path == $0 || path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
    }

    static var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }
    static var launchAtLoginNeedsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Returns an error message when macOS refuses the change.
    static func setLaunchAtLogin(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
