import Foundation

public struct Connection: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var baseURL: String

    public init(id: UUID = UUID(), name: String, baseURL: String) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
    }
}

public struct Attachment: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case image, text, audio }

    public var id = UUID()
    public var name: String
    public var kind: Kind
    /// Image bytes (kind == .image).
    public var data: Data?
    public var mime: String?
    /// Extracted text (kind == .text).
    public var text: String?

    public init(name: String, kind: Kind, data: Data? = nil, mime: String? = nil, text: String? = nil) {
        self.name = name
        self.kind = kind
        self.data = data
        self.mime = mime
        self.text = text
    }
}

public struct ToolRun: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var input: String
    public var output: String

    public init(name: String, input: String, output: String) {
        self.name = name
        self.input = input
        self.output = output
    }
}

public struct Message: Identifiable, Codable, Hashable, Sendable {
    public enum Role: String, Codable, Sendable { case user, assistant }

    public var id = UUID()
    public var role: Role
    public var content: String
    public var reasoning = ""
    public var attachments: [Attachment] = []
    public var model: String?
    public var error: String?
    public var tokens: Int?
    public var toolRuns: [ToolRun]?
    public var date = Date()

    public init(role: Role, content: String, attachments: [Attachment] = [], model: String? = nil) {
        self.role = role
        self.content = content
        self.attachments = attachments
        self.model = model
    }
}

public struct Conversation: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var title = "New chat"
    public var messages: [Message] = []
    public var systemPrompt = ""
    public var temperature: Double?
    public var maxTokens: Int?
    public var connectionID: UUID?
    public var model: String?
    public var pinned = false
    public var webSearch: Bool?
    public var toolsEnabled: Bool?
    public var workspace: String?
    public var autoApprove: Bool?
    public var contextLimit: Int?
    public var extraParams: String?
    /// Older messages are replaced by this summary when the context fills up.
    public var summary: String?
    public var summarized: Int?
    public var updated = Date()

    public init() {}

    public var markdown: String {
        var out = "# \(title)\n"
        for m in messages {
            out += "\n## \(m.role == .user ? "You" : (m.model ?? "Assistant"))\n\n"
            for a in m.attachments { out += "_Attached: \(a.name)_\n\n" }
            out += m.content + "\n"
        }
        return out
    }
}
