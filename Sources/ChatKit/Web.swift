import Foundation

public struct SearchResult: Equatable, Sendable {
    public let title, url, snippet: String
}

public struct SearchConfig: Sendable {
    public enum Provider: String, CaseIterable, Sendable {
        case duckduckgo = "DuckDuckGo", brave = "Brave", tavily = "Tavily", searxng = "SearXNG"
    }
    public var provider: Provider
    public var apiKey: String
    public var searxngURL: String

    public init(provider: Provider = .duckduckgo, apiKey: String = "", searxngURL: String = "") {
        self.provider = provider
        self.apiKey = apiKey
        self.searxngURL = searxngURL
    }
}

public enum Web {
    static let agent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15"
    public static let maxPageCharacters = 12_000

    public static func search(_ query: String, config: SearchConfig, limit: Int = 6) async throws -> [SearchResult] {
        var parts: URLComponents
        var request: URLRequest
        switch config.provider {
        case .duckduckgo:
            parts = URLComponents(string: "https://html.duckduckgo.com/html/")!
            parts.queryItems = [URLQueryItem(name: "q", value: query)]
            request = URLRequest(url: parts.url!)
        case .brave:
            parts = URLComponents(string: "https://api.search.brave.com/res/v1/web/search")!
            parts.queryItems = [URLQueryItem(name: "q", value: query)]
            request = URLRequest(url: parts.url!)
            request.setValue(config.apiKey, forHTTPHeaderField: "X-Subscription-Token")
        case .tavily:
            request = URLRequest(url: URL(string: "https://api.tavily.com/search")!)
            request.httpMethod = "POST"
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "max_results": limit])
        case .searxng:
            guard var p = URLComponents(string: config.searxngURL), p.host != nil else {
                throw APIError("Set your SearXNG URL in Settings → Web search.")
            }
            p.path = (p.path.hasSuffix("/") ? String(p.path.dropLast()) : p.path) + "/search"
            p.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "format", value: "json")]
            request = URLRequest(url: p.url!)
        }
        request.timeoutInterval = 20
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw APIError("\(config.provider.rawValue) search failed (HTTP \(status)).")
        }

        let results: [SearchResult]
        if config.provider == .duckduckgo {
            results = parseDuckDuckGo(String(decoding: data, as: UTF8.self))
        } else {
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let list = (json?["results"] ?? (json?["web"] as? [String: Any])?["results"]) as? [[String: Any]] ?? []
            results = list.compactMap { item in
                guard let url = item["url"] as? String else { return nil }
                return SearchResult(title: plainText(item["title"] as? String ?? url), url: url,
                                    snippet: plainText((item["content"] ?? item["description"]) as? String ?? ""))
            }
        }
        if results.isEmpty { throw APIError("No results from \(config.provider.rawValue). It may be rate limiting; try again or switch provider.") }
        return Array(results.prefix(limit))
    }

    public static func parseDuckDuckGo(_ html: String) -> [SearchResult] {
        let link = #/<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>/#
        let snippet = #/class="result__snippet"[^>]*>([\s\S]*?)</a>/#
        let matches = html.matches(of: link)
        return matches.enumerated().compactMap { index, match in
            var url = String(match.1).replacingOccurrences(of: "&amp;", with: "&")
            if url.hasPrefix("//") { url = "https:" + url }
            if let target = URLComponents(string: url)?.queryItems?.first(where: { $0.name == "uddg" })?.value {
                url = target
            }
            if url.contains("duckduckgo.com/y.js") { return nil }  // advertisement
            // The snippet for a result sits between its link and the next one.
            let end = index + 1 < matches.count ? matches[index + 1].range.lowerBound : html.endIndex
            let text = html[match.range.upperBound..<end].firstMatch(of: snippet).map { String($0.1) } ?? ""
            return SearchResult(title: plainText(String(match.2)), url: url, snippet: plainText(text))
        }
    }

    public static func describe(_ results: [SearchResult]) -> String {
        results.enumerated().map { "[\($0.offset + 1)] \($0.element.title)\n\($0.element.url)\n\($0.element.snippet)" }
            .joined(separator: "\n\n")
    }

    public static func plainText(_ html: String) -> String {
        var s = html
        for pattern in ["(?is)<(script|style|noscript|svg|head|nav|footer)\\b.*?</\\1>", "(?s)<!--.*?-->"] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: "(?i)<(br|/p|/div|/li|/h[1-6]|/tr)[^>]*>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, value) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#x27;", "'"), ("&#39;", "'"), ("&amp;", "&")] {
            s = s.replacingOccurrences(of: entity, with: value)
        }
        s = s.replacingOccurrences(of: "[ \\t\\r]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n[ \\n]*\\n", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Model-chosen URLs must not reach this Mac or the local network.
    public static func isPublic(_ url: URL) -> Bool {
        guard ["http", "https"].contains(url.scheme?.lowercased()), let host = url.host?.lowercased() else { return false }
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".internal") { return false }
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &list) == 0 else { return false }
        defer { freeaddrinfo(list) }
        var node = list
        while let current = node {
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(current.pointee.ai_addr, current.pointee.ai_addrlen, &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST)
            if isPrivate(String(cString: name)) { return false }
            node = current.pointee.ai_next
        }
        return true
    }

    static func isPrivate(_ ip: String) -> Bool {
        var s = ip.lowercased()
        if s.hasPrefix("::ffff:") { s.removeFirst(7) }
        if s.contains(":") {
            return s == "::1" || s == "::" || s.hasPrefix("fc") || s.hasPrefix("fd") || s.hasPrefix("fe8")
                || s.hasPrefix("fe9") || s.hasPrefix("fea") || s.hasPrefix("feb")
        }
        let p = s.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4 else { return true }
        return p[0] == 0 || p[0] == 10 || p[0] == 127 || p[0] >= 224
            || (p[0] == 169 && p[1] == 254) || (p[0] == 172 && (16...31).contains(p[1]))
            || (p[0] == 192 && p[1] == 168) || (p[0] == 100 && (64...127).contains(p[1]))
    }

    private final class Guard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            request.url.map(Web.isPublic) == true ? request : nil
        }
    }

    public static func fetch(_ address: String) async throws -> String {
        guard let url = URL(string: address), isPublic(url) else {
            throw APIError("Only public http(s) addresses can be fetched.")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: Guard())
        let http = response as? HTTPURLResponse
        guard http?.statusCode == 200 else { throw APIError("Page returned HTTP \(http?.statusCode ?? 0).") }
        let type = http?.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? "text/html"
        guard ["text/", "json", "xml"].contains(where: type.contains) else {
            throw APIError("Not a text page (\(type)).")
        }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count >= 2_000_000 { break }
        }
        let body = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        let text = type.contains("html") ? plainText(body) : body
        return String(text.prefix(maxPageCharacters))
    }
}
