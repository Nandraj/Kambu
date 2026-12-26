import Foundation

public struct MCPTool: @unchecked Sendable {
    public let server, name, description: String
    public let schema: [String: Any]
    public var qualified: String {
        String("\(server)__\(name)".map { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" ? $0 : "_" }.prefix(64))
    }
}

/// Minimal Model Context Protocol client over stdio.
public actor MCPServer {
    public struct Config: Codable, Sendable {
        public var command: String
        public var args: [String]?
        public var env: [String: String]?
    }

    public static func parse(_ json: String) throws -> [String: Config] {
        struct File: Codable { let mcpServers: [String: Config] }
        if json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [:] }
        do { return try JSONDecoder().decode(File.self, from: Data(json.utf8)).mcpServers }
        catch { throw APIError("MCP config must look like {\"mcpServers\":{\"name\":{\"command\":\"…\",\"args\":[]}}}") }
    }

    public let name: String
    private let process = Process()
    private let input = Pipe(), output = Pipe()
    private var waiting: [Int: CheckedContinuation<Data, Error>] = [:]
    private var buffer = Data()
    private var nextID = 0

    public init(name: String, config: Config) throws {
        self.name = name
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [config.command] + (config.args ?? [])
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:\(NSHomeDirectory())/.local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
        env.merge(config.env ?? [:]) { $1 }
        process.environment = env
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
    }

    public func start(directory: URL?) async throws -> [MCPTool] {
        if let directory { process.currentDirectoryURL = directory }
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            Task { await self?.receive(data) }
        }
        try process.run()
        _ = try await request("initialize", ["protocolVersion": "2025-06-18", "capabilities": [String: Any](),
                                             "clientInfo": ["name": "Kambu", "version": "3.0"]])
        send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        let result = try await request("tools/list", [:])
        return (result["tools"] as? [[String: Any]] ?? []).compactMap { t in
            guard let tool = t["name"] as? String else { return nil }
            return MCPTool(server: name, name: tool, description: t["description"] as? String ?? "",
                           schema: t["inputSchema"] as? [String: Any] ?? ["type": "object"])
        }
    }

    public func call(_ tool: String, arguments: String) async throws -> String {
        let args = (try? JSONSerialization.jsonObject(with: Data(arguments.utf8))) as? [String: Any] ?? [:]
        let result = try await request("tools/call", ["name": tool, "arguments": args])
        let text = (result["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
        return String(((result["isError"] as? Bool == true ? "Error: " : "") + text).prefix(20_000))
    }

    public func stop() {
        output.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
        fail(APIError("MCP server \(name) stopped."))
    }

    private func request(_ method: String, _ params: [String: Any]) async throws -> [String: Any] {
        nextID += 1
        let id = nextID
        let timeout = Task {
            try await Task.sleep(for: .seconds(90))
            expire(id)
        }
        defer { timeout.cancel() }
        let data = try await withCheckedThrowingContinuation { continuation in
            waiting[id] = continuation
            send(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
        }
        let reply = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let error = reply["error"] as? [String: Any] { throw APIError("MCP \(name): \(error["message"] ?? "error")") }
        return reply["result"] as? [String: Any] ?? [:]
    }

    private func expire(_ id: Int) {
        waiting.removeValue(forKey: id)?.resume(throwing: APIError("MCP \(name) did not answer."))
    }

    private func send(_ message: [String: Any]) {
        guard process.isRunning, var data = try? JSONSerialization.data(withJSONObject: message) else {
            return fail(APIError("MCP server \(name) is not running."))
        }
        data.append(10)
        do { try input.fileHandleForWriting.write(contentsOf: data) } catch { fail(error) }
    }

    private func receive(_ data: Data) {
        if data.isEmpty { return fail(APIError("MCP server \(name) exited.")) }
        buffer.append(data)
        while let end = buffer.firstIndex(of: 10) {
            let line = Data(buffer[buffer.startIndex..<end])
            buffer.removeSubrange(buffer.startIndex...end)
            let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
            if let id = json?["id"] as? Int, json?["method"] == nil {
                waiting.removeValue(forKey: id)?.resume(returning: line)
            }
        }
    }

    private func fail(_ error: Error) {
        let pending = waiting.values
        waiting = [:]
        pending.forEach { $0.resume(throwing: error) }
    }
}
