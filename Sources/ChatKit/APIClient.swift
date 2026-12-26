import Foundation

public struct APIError: LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

public enum StreamEvent: Equatable, Sendable {
    case content(String)
    case reasoning(String)
    case tokens(Int)
    case toolCall(index: Int, id: String?, name: String?, arguments: String)
    case truncated
}

/// Client for any OpenAI-compatible endpoint.
public struct APIClient: Sendable {
    public let baseURL: URL
    public let apiKey: String

    public init(baseURL: String, apiKey: String) throws {
        self.baseURL = try Self.normalize(baseURL)
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Accepts "host:port", ".../v1", ".../v1/" or a full ".../chat/completions" URL.
    public static func normalize(_ raw: String) throws -> URL {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty, !s.contains("://") {
            let local = s.hasPrefix("localhost") || s.hasPrefix("127.") || s.hasPrefix("192.168.")
            s = (local ? "http://" : "https://") + s
        }
        while s.hasSuffix("/") { s.removeLast() }
        if s.hasSuffix("/chat/completions") { s.removeLast("/chat/completions".count) }
        guard let url = URL(string: s), ["http", "https"].contains(url.scheme), url.host != nil else {
            throw APIError("Invalid base URL.")
        }
        return url.path.isEmpty ? url.appendingPathComponent("v1") : url
    }

    private func request(_ path: String) -> URLRequest {
        var r = URLRequest(url: baseURL.appendingPathComponent(path))
        r.timeoutInterval = 600
        if !apiKey.isEmpty { r.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        return r
    }

    public func models() async throws -> [String] {
        var r = request("models")
        r.timeoutInterval = 60
        let (data, response) = try await URLSession.shared.data(for: r)
        try Self.check(response, data)
        return try Self.parseModels(data)
    }

    public static func parseModels(_ data: Data) throws -> [String] {
        let json = try? JSONSerialization.jsonObject(with: data)
        let object = json as? [String: Any]
        guard let list = (object?["data"] ?? object?["models"] ?? json) as? [Any] else {
            throw APIError("The server did not return a model list.")
        }
        let ids = list.compactMap { item -> String? in
            if let s = item as? String { return s }
            let d = item as? [String: Any]
            return (d?["id"] ?? d?["name"]) as? String
        }
        return Array(Set(ids)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// `context` is added to the last user message; `followUp` holds tool calls and results of the current turn.
    public static func body(model: String, conversation: Conversation, history: [Message], context: String = "",
                            followUp: [[String: Any]] = [], tools: [[String: Any]] = []) -> [String: Any] {
        var messages: [[String: Any]] = []
        let system = conversation.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !system.isEmpty { messages.append(["role": "system", "content": system]) }

        let lastUser = history.last { $0.role == .user }?.id
        for m in history.dropFirst(min(conversation.summarized ?? 0, max(0, history.count - 1))) {
            // Lets the model see what it did in earlier turns.
            if m.role == .assistant, !tools.isEmpty, let runs = m.toolRuns, !runs.isEmpty {
                let recent = runs.suffix(12)
                messages.append(["role": "assistant", "content": "", "tool_calls": recent.map {
                    ["id": $0.id.uuidString, "type": "function", "function": ["name": $0.name, "arguments": $0.input]] as [String: Any]
                }])
                for run in recent {
                    messages.append(["role": "tool", "tool_call_id": run.id.uuidString, "content": String(run.output.prefix(1500))])
                }
            }
            var text = m.content
            if m.id == lastUser, !context.isEmpty { text += "\n\n" + context }
            for a in m.attachments where a.kind == .text {
                text += "\n\n<file name=\"\(a.name)\">\n\(a.text ?? "")\n</file>"
            }
            let images = m.role == .user ? m.attachments.filter { $0.kind == .image } : []
            if !images.isEmpty {
                var parts: [[String: Any]] = text.isEmpty ? [] : [["type": "text", "text": text]]
                for a in images {
                    let url = "data:\(a.mime ?? "image/png");base64,\((a.data ?? Data()).base64EncodedString())"
                    parts.append(["type": "image_url", "image_url": ["url": url]])
                }
                messages.append(["role": m.role.rawValue, "content": parts])
            } else if !text.isEmpty {
                messages.append(["role": m.role.rawValue, "content": text])
            }
        }

        var body: [String: Any] = ["model": model, "messages": messages + followUp, "stream": true]
        if !tools.isEmpty { body["tools"] = tools }
        if let extra = conversation.extraParams.flatMap({ try? JSONSerialization.jsonObject(with: Data($0.utf8)) }) as? [String: Any] {
            body.merge(extra.filter { !["model", "messages", "stream", "tools"].contains($0.key) }) { $1 }
        }
        if let t = conversation.temperature { body["temperature"] = t }
        if let n = conversation.maxTokens { body["max_tokens"] = n }
        return body
    }

    /// Parses one response object (a streamed chunk or a full completion).
    public static func events(from data: Data) throws -> [StreamEvent] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if let error = json["error"], !(error is NSNull) { throw APIError(errorMessage(json) ?? "Server error.") }
        var events: [StreamEvent] = []
        if let choice = (json["choices"] as? [[String: Any]])?.first {
            let delta = (choice["delta"] ?? choice["message"]) as? [String: Any]
            if let r = (delta?["reasoning_content"] ?? delta?["reasoning"]) as? String, !r.isEmpty {
                events.append(.reasoning(r))
            }
            if let c = delta?["content"] as? String, !c.isEmpty { events.append(.content(c)) }
            for (offset, call) in (delta?["tool_calls"] as? [[String: Any]] ?? []).enumerated() {
                let function = call["function"] as? [String: Any]
                events.append(.toolCall(index: call["index"] as? Int ?? offset, id: call["id"] as? String,
                                        name: function?["name"] as? String,
                                        arguments: function?["arguments"] as? String ?? ""))
            }
            if choice["finish_reason"] as? String == "length" { events.append(.truncated) }
        }
        if let total = (json["usage"] as? [String: Any])?["total_tokens"] as? Int { events.append(.tokens(total)) }
        return events
    }

    public func chat(model: String, conversation: Conversation, history: [Message]) -> AsyncThrowingStream<StreamEvent, Error> {
        stream(Self.body(model: model, conversation: conversation, history: history))
    }

    public func stream(_ body: [String: Any]) -> AsyncThrowingStream<StreamEvent, Error> {
        let payload = Result { try JSONSerialization.data(withJSONObject: body) }
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var r = request("chat/completions")
                    r.httpMethod = "POST"
                    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    r.httpBody = try payload.get()
                    let (bytes, response) = try await URLSession.shared.bytes(for: r)
                    let http = response as? HTTPURLResponse
                    let isSSE = http?.value(forHTTPHeaderField: "Content-Type")?.contains("event-stream") == true

                    if http?.statusCode != 200 || !isSSE {
                        var data = Data()
                        for try await byte in bytes { data.append(byte) }
                        try Self.check(response, data)
                        // Some servers ignore "stream" and answer with plain JSON.
                        let events = try Self.events(from: data)
                        if events.isEmpty { throw APIError("Unrecognized response from server.") }
                        events.forEach { continuation.yield($0) }
                    } else {
                        for try await line in bytes.lines {
                            guard line.hasPrefix("data:") else { continue }
                            let value = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                            if value == "[DONE]" { break }
                            try Self.events(from: Data(value.utf8)).forEach { continuation.yield($0) }
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// OpenAI-style image generation; returns the image bytes.
    public func generateImage(model: String, prompt: String) async throws -> Data {
        var r = request("images/generations")
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "prompt": prompt, "n": 1])
        let (data, response) = try await URLSession.shared.data(for: r)
        try Self.check(response, data)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let first = (json?["data"] as? [[String: Any]])?.first
        if let b64 = first?["b64_json"] as? String, let image = Data(base64Encoded: b64) { return image }
        if let s = first?["url"] as? String, let url = URL(string: s), ["http", "https"].contains(url.scheme) {
            return try await URLSession.shared.data(from: url).0
        }
        throw APIError("The server returned no image.")
    }

    public func speech(model: String, voice: String, text: String) async throws -> Data {
        var r = request("audio/speech")
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "input": text, "voice": voice.isEmpty ? "alloy" : voice])
        let (data, response) = try await URLSession.shared.data(for: r)
        try Self.check(response, data)
        return data
    }

    public func transcribe(model: String, file: Data, name: String) async throws -> String {
        let boundary = "kambu-\(UUID().uuidString)"
        var r = request("audio/transcriptions")
        r.httpMethod = "POST"
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let safe = name.replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\r", with: "_").replacingOccurrences(of: "\n", with: "_")
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\n\(model)\r\n".utf8)
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safe)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(file)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        r.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: r)
        try Self.check(response, data)
        guard let text = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["text"] as? String else {
            throw APIError("The server returned no transcript.")
        }
        return text
    }

    /// llama.cpp reports the loaded context size at /props.
    public func contextSize() async -> Int? {
        var url = baseURL
        if url.lastPathComponent == "v1" { url.deleteLastPathComponent() }
        var r = URLRequest(url: url.appendingPathComponent("props"))
        r.timeoutInterval = 5
        if !apiKey.isEmpty { r.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        guard let (data, _) = try? await URLSession.shared.data(for: r),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let settings = json["default_generation_settings"] as? [String: Any] else { return nil }
        return settings["n_ctx"] as? Int
    }

    /// Servers listening on the usual local ports (llama.cpp, Ollama, LM Studio, vLLM…).
    public static func discoverLocal() async -> [(name: String, url: String)] {
        let ports = [(8080, "llama.cpp"), (9931, "llama.cpp"), (11434, "Ollama"), (1234, "LM Studio"), (8000, "vLLM / MLX"), (4141, "OpenCode proxy")]
        var found: [(String, String)] = []
        for (port, label) in ports {
            var r = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/models")!)
            r.timeoutInterval = 2
            guard let (data, response) = try? await URLSession.shared.data(for: r),
                  let status = (response as? HTTPURLResponse)?.statusCode else { continue }
            if status == 401 || (status == 200 && (try? parseModels(data)) != nil) {
                found.append(("\(label) (\(port))", "http://127.0.0.1:\(port)/v1"))
            }
        }
        return found
    }

    private static func errorMessage(_ json: [String: Any]) -> String? {
        if let e = json["error"] as? [String: Any] { return e["message"] as? String }
        return (json["error"] ?? json["message"] ?? json["detail"]) as? String
    }

    private static func check(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let detail = json.flatMap(errorMessage) ?? String(decoding: data.prefix(300), as: UTF8.self)
        throw APIError("HTTP \(http.statusCode): \(detail)")
    }
}
