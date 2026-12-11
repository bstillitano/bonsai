import AppKit
import SwiftUI

@main
struct BonsaiApp: App {
    @State private var store = Store()
    @State private var updater = Updater()

    init() {
        if let flag = CommandLine.arguments.first(where: { $0 == "--launch-at-login" || $0 == "--no-launch-at-login" }) {
            let on = flag == "--launch-at-login"
            if let problem = Settings.setLaunchAtLogin(on) { print("Failed: \(problem)") }
            print("Launch at login: \(Settings.launchAtLogin ? "on" : Settings.launchAtLoginNeedsApproval ? "needs approval in System Settings → Login Items" : "off")")
            exit(0)
        }
        if let i = CommandLine.arguments.firstIndex(of: "--icon"), i + 1 < CommandLine.arguments.count {
            BonsaiIcon.writePNG(to: CommandLine.arguments[i + 1])
            exit(0)
        }
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            Self.snapshot(to: CommandLine.arguments[i + 1])
        }
        guard CommandLine.arguments.contains("--dump") else { return }
        for wt in Scanner.discoverRepos(roots: Settings.scanRoots, excluding: Settings.excludedFolders).flatMap(Scanner.listWorktrees).map(Scanner.inspect).map(Scanner.measure) {
            print("\(wt.repo)\t\(wt.name)\t\(Format.size(wt.sizeKB))\tbuild=\(Format.size(wt.buildKB))\t\(wt.verdict)")
        }
        exit(0)
    }

    @MainActor private static func snapshot(to path: String) {
        let store = Store(autoRefresh: false)
        if !CommandLine.arguments.contains("--demo") {
            store.worktrees = Scanner.discoverRepos(roots: Settings.scanRoots, excluding: Settings.excludedFolders).flatMap(Scanner.listWorktrees).map(Scanner.inspect).map(Scanner.measure)
        } else {
            func demo(_ name: String, _ repo: String, _ branch: String, _ gb: Double, _ v: Verdict, build: Double = 0) -> Worktree {
                var wt = Worktree(repo: repo, repoPath: "", path: "/demo/\(name)", branch: branch, missing: false)
                wt.sizeKB = Int64(gb * 1_000_000); wt.buildKB = Int64(build * 1_000_000)
                wt.verdict = v; wt.checked = true; wt.sized = true
                return wt
            }
            var open = demo("search-filters", "web-app", "feature/search-filters", 0.024, .keep("PR #418 open"))
            open.pr = PullRequest(number: 418, state: "OPEN", headRefOid: "", url: "")
            store.worktrees = [
                demo("checkout-redesign", "web-app", "feature/checkout-redesign", 36, .safe("Merged #412"), build: 35.8),
                open,
                demo("onboarding-copy", "web-app", "fix/onboarding-copy", 0.022, .keep("12 uncommitted")),
                { var w = demo("fix-home-specialty-carousel", "api", "fix/home-specialty-carousel", 0.023, .review("Locked by Claude")); w.locked = "claude session fix-home-specialty-carousel (pid 86257 start Fri Dec 11 02:33:19 2026)"; return w }(),
                demo("rate-limits", "api", "fix/rate-limit-headers", 0.9, .review("Commits after merge")),
                demo("payments-v2", "api", "feature/payments-v2", 4.2, .keep("3 uncommitted"), build: 3.9),
                demo("button-loading", "design-system", "feature/button-loading", 0.003, .safe("Merged #88")),
            ]
        }
        store.scanning = false
        if CommandLine.arguments.contains("--progress") {
            store.progress = Store.Progress(verb: "Removing", total: 19, done: 7)
            store.busy = Set(store.worktrees.prefix(2).map(\.path))
        }
        if CommandLine.arguments.contains("--confirm") {
            store.confirmation = Confirmation(title: "Remove 3 worktrees?",
                message: "checkout-redesign\nbutton-loading\nsearch-filters\n\nFrees 36.9 GB.", button: "Remove") { _ in }
        }
        store.lastScan = Date()
        _ = NSApplication.shared
        NSApp.appearance = NSAppearance(named: CommandLine.arguments.contains("--light") ? .aqua : .darkAqua)
        let host = NSHostingView(rootView: ContentView(snapshot: true)
            .environment(store)
            .environment(Updater(autoCheck: false))
            .background(Color(nsColor: .windowBackgroundColor)))
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
        if let tiff = BonsaiMark.menuBarImage().tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + ".menubar.png"))
        }
        exit(0)
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView().environment(store).environment(updater)
        } label: {
            Image(nsImage: BonsaiMark.menuBarImage())
        }
        .menuBarExtraStyle(.window)
    }
}
