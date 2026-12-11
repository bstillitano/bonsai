import Foundation

struct PullRequest: Decodable {
    let number: Int
    let state: String
    let headRefOid: String
    let url: String
}

enum Verdict {
    case safe(String)
    case review(String)
    case keep(String)

    var reason: String {
        switch self { case .safe(let r), .review(let r), .keep(let r): r }
    }
    var isSafe: Bool { if case .safe = self { true } else { false } }
}

struct Worktree: Identifiable {
    var id: String { path }
    let repo: String
    let repoPath: String
    let path: String
    let branch: String?
    let missing: Bool
    var locked: String?
    var dirty = 0
    var ahead = 0
    var pr: PullRequest?
    var sizeKB: Int64 = 0
    var buildDirs: [String] = []
    var buildKB: Int64 = 0
    var verdict: Verdict = .review("Checking…")
    var checked = false
    var sized = false

    var name: String { (path as NSString).lastPathComponent }
}

enum Scanner {
    static let buildDirNames: Set<String> = [
        "DerivedData", "DerivedData.noindex", "BuildDerivedData", ".build", "build", "Pods",
        "node_modules", ".next", ".nuxt", ".svelte-kit", ".turbo", ".parcel-cache", ".expo", "dist", "out", "coverage",
        "target", ".gradle", ".cxx", "bin", "obj",
        ".venv", "venv", "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".tox",
        ".dart_tool", ".terraform", ".cache",
    ]
    private static let skipDirs: Set<String> = buildDirNames.union([
        "Library", "Applications", "Movies", "Music", "Pictures", "Public", "System", "vendor",
    ])

    static func discoverRepos(roots: [String], excluding excluded: [String] = [], maxDepth: Int = 4) -> [String] {
        let fm = FileManager.default
        var repos: [String] = []
        var queue = roots.map { ($0, 0) }
        var seen = Set<String>()
        while !queue.isEmpty {
            let (dir, depth) = queue.removeFirst()
            guard seen.insert(dir).inserted, !Settings.isExcluded(dir, by: excluded) else { continue }
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dir + "/.git", isDirectory: &isDir) {
                if isDir.boolValue {
                    repos.append(dir)
                } else {
                    let common = Shell.git(dir, "rev-parse", "--path-format=absolute", "--git-common-dir").out
                    let main = String(common.dropLast(5))
                    if common.hasSuffix("/.git"), !Settings.isExcluded(main, by: excluded) { repos.append(main) }
                }
                continue
            }
            guard depth < maxDepth else { continue }
            for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where !name.hasPrefix(".") && !skipDirs.contains(name) {
                let child = dir + "/" + name
                var childIsDir: ObjCBool = false
                if fm.fileExists(atPath: child, isDirectory: &childIsDir), childIsDir.boolValue,
                   (try? fm.destinationOfSymbolicLink(atPath: child)) == nil {
                    queue.append((child, depth + 1))
                }
            }
        }
        var unique = Set<String>()
        return repos.filter { unique.insert($0).inserted }
    }

    static func buildOutput(in path: String) -> [String] {
        Shell.git(path, "ls-files", "--others", "--ignored", "--exclude-standard", "--directory", "--no-empty-directory")
            .lines
            .filter { $0.hasSuffix("/") }
            .map { String($0.dropLast()) }
            .filter { buildDirNames.contains(($0 as NSString).lastPathComponent) }
            .map { path + "/" + $0 }
    }

    static func listWorktrees(repo: String) -> [Worktree] {
        let out = Shell.git(repo, "worktree", "list", "--porcelain").out
        let blocks = out.components(separatedBy: "\n\n").dropFirst()
        return blocks.compactMap { block in
            var path: String?, branch: String?, missing = false, locked: String?
            for line in block.split(separator: "\n") {
                if line.hasPrefix("worktree ") { path = String(line.dropFirst(9)) }
                if line.hasPrefix("branch refs/heads/") { branch = String(line.dropFirst(18)) }
                if line.hasPrefix("prunable") { missing = true }
                if line == "locked" || line.hasPrefix("locked ") { locked = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces) }
            }
            guard let path else { return nil }
            missing = missing || !FileManager.default.fileExists(atPath: path)
            var wt = Worktree(repo: (repo as NSString).lastPathComponent, repoPath: repo, path: path, branch: branch, missing: missing)
            wt.locked = locked
            return wt
        }
    }

    static func inspect(_ input: Worktree) -> Worktree {
        var wt = input
        guard !wt.missing else {
            wt.verdict = .safe("Folder missing, prune")
            wt.checked = true
            return wt
        }
        let p = wt.path
        wt.dirty = Shell.git(p, "status", "--porcelain").lines.count

        var base = Shell.git(p, "symbolic-ref", "--short", "refs/remotes/origin/HEAD").out
        if base.isEmpty {
            base = ["origin/main", "origin/master", "origin/develop"]
                .first { Shell.git(p, "rev-parse", "--verify", "-q", $0).ok } ?? "origin/main"
        }
        wt.ahead = Int(Shell.git(p, "rev-list", "--count", "\(base)..HEAD").out) ?? -1
        let head = Shell.git(p, "rev-parse", "HEAD").out

        if let branch = wt.branch {
            let json = Shell.run("gh", ["pr", "list", "--head", branch, "--state", "all", "--limit", "1",
                                        "--json", "number,state,headRefOid,url"], cwd: p).out
            wt.pr = (try? JSONDecoder().decode([PullRequest].self, from: Data(json.utf8)))?.first
        }

        wt.buildDirs = buildOutput(in: p)
        wt.verdict = verdict(wt, head: head)
        wt.checked = true
        return wt
    }

    static func measure(_ input: Worktree) -> Worktree {
        var wt = input
        if !wt.missing {
            wt.buildKB = wt.buildDirs.reduce(0) { $0 + Shell.sizeKB($1) }
            wt.sizeKB = Shell.sizeKB(wt.path)
        }
        wt.sized = true
        return wt
    }

    static func containedInPR(_ wt: Worktree, head: String, pr: PullRequest) -> Bool {
        if pr.headRefOid == head { return true }
        if !Shell.git(wt.path, "cat-file", "-e", "\(pr.headRefOid)^{commit}").ok {
            Shell.git(wt.path, "fetch", "-q", "origin", "refs/pull/\(pr.number)/head")
        }
        return Shell.git(wt.path, "merge-base", "--is-ancestor", head, pr.headRefOid).ok
    }

    static func verdict(_ wt: Worktree, head: String) -> Verdict {
        if wt.dirty > 0 { return .keep("\(wt.dirty) uncommitted") }
        if let reason = wt.locked { return .review(reason.lowercased().hasPrefix("claude") ? "Locked by Claude" : "Locked") }
        if let pr = wt.pr {
            switch pr.state {
            case "OPEN": return .keep("PR #\(pr.number) open")
            case "MERGED":
                return containedInPR(wt, head: head, pr: pr) ? .safe("Merged #\(pr.number)") : .review("Commits after merge")
            default:
                return wt.ahead == 0 ? .safe("PR closed, nothing new") : .review("PR closed, \(wt.ahead) commits")
            }
        }
        if wt.ahead == 0 { return .safe("Nothing new") }
        return .review(wt.ahead < 0 ? "Can't compare" : "\(wt.ahead) commits, no PR")
    }
}
