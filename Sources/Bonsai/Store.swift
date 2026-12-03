import AppKit
import ServiceManagement
import Foundation
import Observation
import os

private let log = Logger(subsystem: "com.bstillitano.bonsai", category: "scan")

@MainActor
@Observable
final class Store {
    var worktrees: [Worktree] = []
    var scanning = false
    var busy: Set<String> = []
    var confirmation: Confirmation?
    var progress: Progress?

    var result: Summary?

    struct Progress {
        let verb: String
        let total: Int
        var done = 0
        var freedKB: Int64 = 0
        var failures: [String] = []
    }

    struct Summary: Equatable {
        let id = UUID()
        let text: String
    }
    var pickingFolder: FolderPick?
    var launchAtLogin = Settings.launchAtLogin
    var scanRoots = Settings.scanRoots { didSet { Settings.scanRoots = scanRoots } }
    var excluded = Settings.excludedFolders { didSet { Settings.excludedFolders = excluded } }

    enum FolderPick { case scan, exclude }
    var lastScan: Date?
    var ghReady = true
    var diskFree: Int64 = 0
    var diskTotal: Int64 = 0

    init(autoRefresh: Bool = true) {
        readDisk()
        if autoRefresh { refresh() }
    }

    var safe: [Worktree] { worktrees.filter { $0.checked && $0.verdict.isSafe } }
    var safeKB: Int64 { safe.reduce(0) { $0 + $1.sizeKB } }
    var buildKB: Int64 { worktrees.filter { !$0.verdict.isSafe }.reduce(0) { $0 + $1.buildKB } }
    var maxKB: Int64 { worktrees.map(\.sizeKB).max() ?? 0 }

    private func readDisk() {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        diskFree = values?.volumeAvailableCapacityForImportantUsage ?? 0
        diskTotal = Int64(values?.volumeTotalCapacity ?? 0)
    }
    var byRepo: [(String, [Worktree])] {
        Dictionary(grouping: worktrees, by: \.repo).sorted { $0.key < $1.key }
            .map { ($0.key, $0.value.sorted { ($0.sizeKB, $1.name) > ($1.sizeKB, $0.name) }) }
    }

    func refresh() {
        guard !scanning else { return }
        scanning = true
        log.notice("scan start")
        let roots = scanRoots, excluded = excluded
        DispatchQueue.global(qos: .userInitiated).async {
            let ghReady = Shell.run("gh", ["auth", "status"]).ok
            self.onMain { $0.ghReady = ghReady }
            var seen = Set<String>()
            let listed = Scanner.discoverRepos(roots: roots, excluding: excluded).flatMap(Scanner.listWorktrees)
                .filter { seen.insert($0.path).inserted && !Settings.isExcluded($0.path, by: excluded) && !Settings.isExcluded($0.repoPath, by: excluded) }
            log.notice("listed \(listed.count) worktrees")
            self.onMain { $0.merge(listed) }

            let group = DispatchGroup()
            for wt in listed {
                DispatchQueue.global(qos: .userInitiated).async(group: group) {
                    let checked = Scanner.inspect(wt)
                    self.onMain { $0.update(checked, keepSize: true) }
                    let sized = Scanner.measure(checked)
                    self.onMain { $0.update(sized, keepSize: false) }
                }
            }
            self.onMain(group: group) {
                $0.scanning = false
                $0.lastScan = Date()
                $0.readDisk()
                log.notice("scan done")
            }
        }
    }

    private nonisolated func onMain(group: DispatchGroup? = nil, _ body: @escaping @MainActor (Store) -> Void) {
        let run = { MainActor.assumeIsolated { body(self) } }
        if let group { group.notify(queue: .main, execute: run) } else { DispatchQueue.main.async(execute: run) }
    }

    private func merge(_ listed: [Worktree]) {
        let existing = Dictionary(uniqueKeysWithValues: worktrees.map { ($0.path, $0) })
        worktrees = listed.map { existing[$0.path] ?? $0 }
    }

    private func update(_ wt: Worktree, keepSize: Bool) {
        guard let i = worktrees.firstIndex(where: { $0.path == wt.path }) else { return }
        var next = wt
        if keepSize && worktrees[i].sized {
            next.sizeKB = worktrees[i].sizeKB
            next.buildKB = worktrees[i].buildKB
            next.sized = true
        }
        worktrees[i] = next
    }

    func addFolder(_ path: String, as kind: FolderPick) {
        switch kind {
        case .scan: if !scanRoots.contains(path) { scanRoots.append(path) }
        case .exclude: if !excluded.contains(path) { excluded.append(path) }
        }
        refresh()
    }

    func removeFolder(_ path: String, from kind: FolderPick) {
        switch kind {
        case .scan: scanRoots.removeAll { $0 == path }
        case .exclude: excluded.removeAll { $0 == path }
        }
        refresh()
    }

    func setLaunchAtLogin(_ on: Bool) {
        let problem = Settings.setLaunchAtLogin(on)
        launchAtLogin = Settings.launchAtLogin
        if on && Settings.launchAtLoginNeedsApproval {
            confirmation = Confirmation(
                title: "Allow Bonsai to open at login",
                message: "macOS needs your OK. Turn Bonsai on under System Settings → General → Login Items.",
                button: "Open Login Items", destructive: false
            ) { _ in SMAppService.openSystemSettingsLoginItems() }
        } else if let problem {
            confirmation = Confirmation(title: "Couldn't change Launch at Login", message: problem, button: "OK", destructive: false) { _ in }
        }
    }

    func remove(_ targets: [Worktree]) {
        guard !targets.isEmpty else { return }
        let total = Format.size(targets.reduce(0) { $0 + $1.sizeKB })
        let message = targets.count == 1
            ? "\(targets[0].path)\n\n\(targets[0].verdict.reason). Frees \(total)."
            : targets.map(\.name).joined(separator: "\n") + "\n\nFrees \(total)."
        let unsafe = targets.filter { !$0.verdict.isSafe }
        let locked = targets.filter { $0.locked != nil }
        confirm(
            title: targets.count == 1 ? "Remove worktree \(targets[0].name)?" : "Remove \(targets.count) worktrees?",
            message: message + (unsafe.isEmpty ? "" : "\n\n⚠️ Not marked safe: work here may be lost.")
                + (locked.isEmpty ? "" : "\n\n🔒 Locked, so another tool may be using it. It will be removed anyway."),
            button: "Remove"
        ) { $0.removeConfirmed(targets) }
    }

    private func removeConfirmed(_ targets: [Worktree]) {
        perform(targets, verb: "Removing", freed: \.sizeKB, summary: { n in "Removed \(n) worktree\(n == 1 ? "" : "s")" }) { wt in
            if wt.missing {
                let r = Shell.git(wt.repoPath, "worktree", "prune")
                return r.ok ? nil : Store.describe(r.err)
            }
            var args = ["-C", wt.repoPath, "worktree", "remove", "--force"]
            if wt.locked != nil { args.append("--force") }
            let r = Shell.run("git", args + [wt.path])
            if !r.ok {
                guard r.err.contains("submodule") else { return Store.describe(r.err) }
                do { try FileManager.default.removeItem(atPath: wt.path) } catch { return error.localizedDescription }
                Shell.git(wt.repoPath, "worktree", "prune")
            }
            if let branch = wt.branch { Shell.git(wt.repoPath, "branch", "-D", branch) }
            return nil
        }
    }

    private nonisolated static func describe(_ err: String) -> String {
        let line = err.split(separator: "\n").first.map(String.init) ?? "Unknown error"
        for prefix in ["fatal: ", "error: "] where line.hasPrefix(prefix) { return String(line.dropFirst(prefix.count)) }
        return line
    }

    func cleanBuild(_ wt: Worktree) {
        confirm(
            title: "Delete build output in \(wt.name)?",
            message: wt.buildDirs.map { ($0 as NSString).lastPathComponent }.joined(separator: "\n")
                + "\n\nFrees \(Format.size(wt.buildKB)). It's regenerated next time you build or install.",
            button: "Delete"
        ) { $0.cleanBuildConfirmed(wt) }
    }

    private func cleanBuildConfirmed(_ wt: Worktree) {
        perform([wt], verb: "Cleaning", freed: \.buildKB, summary: { _ in "Cleared build output" }) { wt in
            for dir in wt.buildDirs {
                do { try FileManager.default.removeItem(atPath: dir) } catch { return error.localizedDescription }
            }
            return nil
        }
    }

    /// Runs work one at a time per repo (git locks shared refs), repos in parallel.
    private func perform(_ targets: [Worktree], verb: String, freed: @escaping (Worktree) -> Int64,
                         summary: @escaping (Int) -> String, _ work: @escaping (Worktree) -> String?) {
        guard progress == nil, !targets.isEmpty else { return }
        progress = Progress(verb: verb, total: targets.count)
        result = nil
        // git is often near-instant, so pace each step enough for the progress to be seen.
        let minStep = min(0.4, max(0.08, 1.5 / Double(targets.count)))
        targets.forEach { busy.insert($0.path) }
        let group = DispatchGroup()
        for (_, items) in Dictionary(grouping: targets, by: \.repoPath) {
            DispatchQueue.global(qos: .userInitiated).async(group: group) {
                for wt in items {
                    let started = Date()
                    let failure = work(wt)
                    let elapsed = Date().timeIntervalSince(started)
                    if elapsed < minStep { Thread.sleep(forTimeInterval: minStep - elapsed) }
                    self.onMain { s in
                        s.progress?.done += 1
                        if let failure {
                            s.progress?.failures.append("\(wt.name): \(failure)")
                        } else {
                            s.progress?.freedKB += freed(wt)
                        }
                        s.busy.remove(wt.path)
                    }
                }
            }
        }
        onMain(group: group) { s in
            let failures = s.progress?.failures ?? []
            let succeeded = targets.count - failures.count
            let freedKB = s.progress?.freedKB ?? 0
            s.progress = nil
            s.readDisk()
            s.refresh()
            if succeeded > 0 {
                let summaryText = summary(succeeded) + (freedKB > 0 ? " · freed \(Format.size(freedKB))" : "")
                let shown = Summary(text: summaryText)
                s.result = shown
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                    MainActor.assumeIsolated { if s.result == shown { s.result = nil } }
                }
            }
            guard !failures.isEmpty else { return }
            s.confirmation = Confirmation(
                title: "Couldn't finish \(failures.count) of \(targets.count)",
                message: failures.joined(separator: "\n\n"),
                button: "OK", destructive: false, showsCancel: false
            ) { _ in }
        }
    }

    private func confirm(title: String, message: String, button: String, then action: @escaping (Store) -> Void) {
        confirmation = Confirmation(title: title, message: message, button: button, action: action)
    }
}

struct Confirmation {
    let title: String
    let message: String
    let button: String
    var destructive = true
    var showsCancel = true
    let action: (Store) -> Void
}

enum Format {
    static func size(_ kb: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: kb * 1024, countStyle: .file)
    }
}

extension Format {
    static func bytes(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }
}

extension Format {
    private static func parts(_ b: Int64) -> [String] {
        let s = ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
        let p = s.split(separator: " ").map(String.init)
        return p.count == 2 ? p : [s, ""]
    }
    static func number(_ b: Int64) -> String {
        let n = parts(b)[0]
        guard let d = Double(n) else { return n }
        return d >= 10 ? String(Int(d.rounded())) : String(format: "%.1f", d)
    }
    static func unit(_ b: Int64) -> String { parts(b)[1] }
}
