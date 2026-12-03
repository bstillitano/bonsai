import Foundation

struct ShellResult {
    let status: Int32
    let out: String
    var err = ""
    var ok: Bool { status == 0 }
    var lines: [String] { out.split(separator: "\n").map(String.init) }
}

enum Shell {
    static let env: [String: String] = {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GH_PROMPT_DISABLED"] = "1"
        return env
    }()

    @discardableResult
    static func run(_ tool: String, _ args: [String], cwd: String? = nil) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + args
        process.environment = env
        if let cwd { process.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        let pipe = Pipe(), errPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errPipe
        do { try process.run() } catch { return ShellResult(status: -1, out: "", err: error.localizedDescription) }
        var errData = Data()
        let errDone = DispatchGroup()
        errDone.enter()
        DispatchQueue.global().async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            errDone.leave()
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        errDone.wait()
        let trim = { (d: Data) in String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
        return ShellResult(status: process.terminationStatus, out: trim(data), err: trim(errData))
    }

    @discardableResult
    static func git(_ dir: String, _ args: String...) -> ShellResult {
        run("git", ["-C", dir] + args)
    }

    static func sizeKB(_ path: String) -> Int64 {
        let r = run("du", ["-sk", path])
        return Int64(r.out.split(separator: "\t").first ?? "") ?? 0
    }
}
