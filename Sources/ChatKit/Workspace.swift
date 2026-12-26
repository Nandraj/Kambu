import Foundation

/// The folder an agent may work in. File tools cannot leave it.
public struct Workspace: Sendable {
    public let root: URL

    public init(path: String) throws {
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw APIError("Workspace folder not found: \(path)")
        }
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        guard url.path != "/", url.path != home else {
            throw APIError("Pick a project folder, not your whole disk or home folder.")
        }
        root = url
    }

    /// Resolves symlinks of the deepest existing ancestor, so links can't escape.
    public func resolve(_ path: String) throws -> URL {
        var existing = (path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path)).standardizedFileURL
        var rest: [String] = []
        while (try? FileManager.default.attributesOfItem(atPath: existing.path)) == nil, existing.path != "/" {
            rest.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        var url = existing.resolvingSymlinksInPath()
        for part in rest { url.appendPathComponent(part) }
        // A dangling link still resolves to itself; refuse it.
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
            throw APIError("\(path) is a link that can't be resolved.")
        }
        guard url.path == root.path || url.path.hasPrefix(root.path + "/") else {
            throw APIError("\(path) is outside the workspace.")
        }
        return url
    }

    /// Files that run code later or change how git behaves always need approval.
    public func isSensitive(_ path: String) -> Bool {
        guard let url = try? resolve(path) else { return true }
        return url.pathComponents.contains { $0.lowercased() == ".git" }
    }

    private static let skipped: Set<String> = [".git", "node_modules", ".build", "build", "dist", "target", ".venv", "__pycache__", "DerivedData"]

    private func walk(_ start: URL, depth: Int, limit: Int, _ visit: (URL, Bool) -> Void) {
        var count = 0
        func recurse(_ folder: URL, _ level: Int) {
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []
            for item in items.sorted(by: { $0.path < $1.path }) {
                if count >= limit { return }
                let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values?.isSymbolicLink == true { continue }
                let folder = values?.isDirectory == true
                count += 1
                visit(item, folder)
                if folder, level < depth, !Self.skipped.contains(item.lastPathComponent) { recurse(item, level + 1) }
            }
        }
        recurse(start, 1)
    }

    private func relative(_ url: URL) -> String {
        let p = url.resolvingSymlinksInPath().path
        return p.hasPrefix(root.path + "/") ? String(p.dropFirst(root.path.count + 1)) : p
    }

    public func list(_ path: String, depth: Int) throws -> String {
        let start = try resolve(path.isEmpty ? "." : path)
        var lines: [String] = []
        walk(start, depth: max(1, min(depth, 6)), limit: 500) { url, folder in
            lines.append(relative(url) + (folder ? "/" : ""))
        }
        return lines.isEmpty ? "(empty)" : lines.joined(separator: "\n")
    }

    private func text(_ url: URL) throws -> String {
        let size = (try url.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0
        guard size <= 4_000_000 else { throw APIError("File is larger than 4 MB.") }
        guard let s = String(data: try Data(contentsOf: url), encoding: .utf8), !s.contains("\0") else {
            throw APIError("Not a UTF-8 text file.")
        }
        return s
    }

    public func read(_ path: String, offset: Int, limit: Int) throws -> String {
        let lines = try text(resolve(path)).components(separatedBy: "\n")
        let first = max(1, offset)
        guard first <= lines.count else { return "(file has \(lines.count) lines)" }
        let last = min(lines.count, first - 1 + max(1, min(limit, 2000)))
        var out = (first...last).map { "\($0)\t\(lines[$0 - 1].prefix(2000))" }.joined(separator: "\n")
        if last < lines.count { out += "\n… \(lines.count - last) more lines (use offset=\(last + 1))" }
        return out
    }

    public func search(_ pattern: String, path: String) throws -> String {
        let regex = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        let start = try resolve(path.isEmpty ? "." : path)
        var hits: [String] = []
        func scan(_ url: URL) {
            guard hits.count < 100, let content = try? text(url) else { return }
            for (n, line) in content.components(separatedBy: "\n").enumerated() where hits.count < 100 {
                if regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                    hits.append("\(relative(url)):\(n + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(200))")
                }
            }
        }
        var isDirectory: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: start.path, isDirectory: &isDirectory)
        if isDirectory.boolValue { walk(start, depth: 20, limit: 5000) { url, folder in if !folder { scan(url) } } }
        else { scan(start) }
        return hits.isEmpty ? "No matches." : hits.joined(separator: "\n")
    }

    public func write(_ path: String, content: String) throws -> String {
        let url = try resolve(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return "Wrote \(content.components(separatedBy: "\n").count) lines to \(relative(url))."
    }

    public func edit(_ path: String, old: String, new: String, all: Bool) throws -> String {
        let url = try resolve(path)
        let content = try text(url)
        let count = old.isEmpty ? 0 : content.components(separatedBy: old).count - 1
        guard count > 0 else { throw APIError("old_text was not found. Read the file and copy the text exactly.") }
        guard all || count == 1 else { throw APIError("old_text occurs \(count) times. Add surrounding lines or set replace_all.") }
        try content.replacingOccurrences(of: old, with: new).write(to: url, atomically: true, encoding: .utf8)
        return "Edited \(relative(url)) (\(count) replacement\(count == 1 ? "" : "s"))."
    }

    /// Runs a shell command in the workspace. Sandboxed commands can't use the network,
    /// write outside the workspace and temp folders, or read common credential folders.
    public func run(_ command: String, sandboxed: Bool, timeout: Int) async throws -> String {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: log) }
        let handle = try FileHandle(forWritingTo: log)

        var argv = ["/bin/zsh", "-c", command]
        if sandboxed {
            func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
            let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
            let secrets = [".ssh", ".aws", ".gnupg", ".config/gh", "Library/Keychains", "Library/Application Support/ChatDock"]
                .map { "(subpath \(quote(home + "/" + $0)))" }.joined(separator: " ")
            let profile = """
            (version 1)(allow default)(deny network*)(deny file-write*)
            (allow file-write* (subpath \(quote(root.path))) (subpath "/private/tmp") (subpath "/private/var/folders") (literal "/dev/null"))
            (deny file-write* (subpath \(quote(root.path + "/.git/hooks"))) (literal \(quote(root.path + "/.git/config"))))
            (deny file-read* \(secrets))
            """
            argv = ["/usr/bin/sandbox-exec", "-p", profile] + argv
        }

        let process = Process()
        // setpgrp gives the command its own process group, so Stop and timeouts kill its children too.
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = ["-e", "setpgrp; exec @ARGV or die", "--"] + argv
        process.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        process.environment = env
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = handle
        process.standardError = handle
        try process.run()

        let group = process.processIdentifier
        let deadline = Date().addingTimeInterval(TimeInterval(max(1, min(timeout, 600))))
        var note = ""
        while process.isRunning {
            if Task.isCancelled || Date() > deadline {
                note = Task.isCancelled ? "\n[cancelled]" : "\n[timed out]"
                kill(-group, SIGKILL)
                process.waitUntilExit()
                break
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        kill(-group, SIGKILL)  // background children
        try handle.close()

        var out = String(decoding: (try? Data(contentsOf: log)) ?? Data(), as: UTF8.self)
        if out.count > 12_000 { out = out.prefix(6000) + "\n… output trimmed …\n" + out.suffix(6000) }
        return "exit \(process.isRunning ? -1 : process.terminationStatus)\n\(out)\(note)"
    }

    /// Project instructions, if the folder has any.
    public var instructions: String {
        for name in ["AGENTS.md", "CLAUDE.md"] {
            if let url = try? resolve(name), let s = try? String(contentsOf: url, encoding: .utf8) {
                return String(s.prefix(8000))
            }
        }
        return ""
    }
}
