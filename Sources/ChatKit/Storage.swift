import Foundation
import Security

/// One JSON file per chat, so saving stays cheap as history grows.
public struct Storage: Sendable {
    public let root: URL
    private var chats: URL { root.appendingPathComponent("chats") }

    public init(root: URL? = nil) {
        self.root = root ?? URL.applicationSupportDirectory.appendingPathComponent("ChatDock")
        try? FileManager.default.createDirectory(at: self.root.appendingPathComponent("chats"),
                                                 withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
    }

    public func loadConnections() -> [Connection] {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("connections.json")) else { return [] }
        return (try? JSONDecoder().decode([Connection].self, from: data)) ?? []
    }

    public func save(_ connections: [Connection]) throws {
        try JSONEncoder().encode(connections).write(to: root.appendingPathComponent("connections.json"), options: .atomic)
    }

    public func loadConversations() -> [Conversation] {
        let files = (try? FileManager.default.contentsOfDirectory(at: chats, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Conversation.self, from: Data(contentsOf: $0)) }
            .sorted { $0.updated > $1.updated }
    }

    public func save(_ c: Conversation) throws {
        try JSONEncoder().encode(c).write(to: file(c.id), options: .atomic)
    }

    public func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(id))
    }

    private func file(_ id: UUID) -> URL { chats.appendingPathComponent("\(id.uuidString).json") }
}

/// API keys live in the login Keychain, never in the JSON files.
public enum Keychain {
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.chatdock",
         kSecAttrAccount as String: id.uuidString]
    }

    public static func get(_ id: UUID) -> String {
        var q = query(id)
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func set(_ value: String, for id: UUID) throws {
        SecItemDelete(query(id) as CFDictionary)
        guard !value.isEmpty else { return }
        var q = query(id)
        q[kSecValueData as String] = Data(value.utf8)
        let status = SecItemAdd(q as CFDictionary, nil)
        if status != errSecSuccess { throw APIError("Could not save the key to Keychain (\(status)).") }
    }
}
