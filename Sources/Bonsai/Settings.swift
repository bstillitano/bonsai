import AppKit
import ServiceManagement

enum Settings {
    private static let rootsKey = "scanRoots"

    static var scanRoots: [String] {
        get { UserDefaults.standard.stringArray(forKey: rootsKey) ?? [NSHomeDirectory()] }
        set { UserDefaults.standard.set(newValue, forKey: rootsKey) }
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
