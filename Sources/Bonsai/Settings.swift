import AppKit
import ServiceManagement

enum Settings {
    private static let rootsKey = "scanRoots"

    static var scanRoots: [String] {
        get { UserDefaults.standard.stringArray(forKey: rootsKey) ?? [NSHomeDirectory()] }
        set { UserDefaults.standard.set(newValue, forKey: rootsKey) }
    }

    static var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    }
}
