import AppKit
import ServiceManagement

enum Settings {
    private static let rootsKey = "scanRoots"

    static var scanRoots: [String] {
        get { UserDefaults.standard.stringArray(forKey: rootsKey) ?? [NSHomeDirectory()] }
        set { UserDefaults.standard.set(newValue, forKey: rootsKey) }
    }

    @MainActor static func pickFolder() -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add"
        panel.message = "Choose a folder to scan for git repositories"
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    }
}
