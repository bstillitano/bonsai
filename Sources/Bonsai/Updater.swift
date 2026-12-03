import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class Updater {
    enum State: Equatable {
        case idle, checking, upToDate, available(String), installing, failed(String)
    }

    var state: State = .idle

    static let repo = Bundle.main.object(forInfoDictionaryKey: "WBUpdateRepo") as? String
    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    private var timer: Timer?

    init(autoCheck: Bool = true) {
        guard autoCheck, Self.repo != nil else { return }
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    var available: String? {
        if case .available(let v) = state { v } else { nil }
    }

    func check() {
        guard let repo = Self.repo, state != .installing else { return }
        state = .checking
        DispatchQueue.global(qos: .utility).async {
            let r = Shell.run("gh", ["release", "view", "--repo", repo, "--json", "tagName", "-q", ".tagName"])
            let tag = r.out
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard r.ok, !tag.isEmpty else { self.state = .failed("Couldn't reach \(repo)"); return }
                    let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                    self.state = Self.isNewer(version, than: Self.current) ? .available(version) : .upToDate
                }
            }
        }
    }

    func install() {
        guard let repo = Self.repo, let version = available else { return }
        state = .installing
        let appURL = Bundle.main.bundleURL
        DispatchQueue.global(qos: .userInitiated).async {
            let error = Self.download(repo: repo, tag: "v\(version)", replacing: appURL)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let error {
                        self.state = .failed(error)
                        return
                    }
                    let relaunch = Process()
                    relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
                    relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", appURL.path]
                    try? relaunch.run()
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private nonisolated static func download(repo: String, tag: String, replacing appURL: URL) -> String? {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("Bonsai-update-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tmp) }
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)

        guard Shell.run("gh", ["release", "download", tag, "--repo", repo, "--pattern", "*.zip", "--dir", tmp.path]).ok,
              let zip = (try? fm.contentsOfDirectory(atPath: tmp.path))?.first(where: { $0.hasSuffix(".zip") })
        else { return "Download failed" }

        let unpacked = tmp.appendingPathComponent("unpacked")
        guard Shell.run("ditto", ["-x", "-k", tmp.appendingPathComponent(zip).path, unpacked.path]).ok else {
            return "Couldn't unpack update"
        }
        let newApp = unpacked.appendingPathComponent("Bonsai.app")
        guard fm.fileExists(atPath: newApp.path) else { return "Update is missing Bonsai.app" }
        Shell.run("xattr", ["-dr", "com.apple.quarantine", newApp.path])

        do {
            _ = try fm.replaceItemAt(appURL, withItemAt: newApp)
        } catch {
            return "Couldn't replace the app: \(error.localizedDescription)"
        }
        return nil
    }

    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
