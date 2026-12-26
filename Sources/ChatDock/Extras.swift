import SwiftUI
import Carbon.HIToolbox
import ChatKit

struct Prompt: Identifiable, Codable, Hashable {
    var id = UUID()
    var command: String
    var text: String

    static let defaults = [
        Prompt(command: "summarize", text: "Summarize this in a few bullet points:\n\n"),
        Prompt(command: "explain", text: "Explain this simply, with an example:\n\n"),
        Prompt(command: "review", text: "Review this code for bugs and suggest improvements:\n\n"),
        Prompt(command: "grammar", text: "Fix the grammar and keep the meaning and tone:\n\n"),
        Prompt(command: "translate", text: "Translate this into English:\n\n"),
    ]

    static func load() -> [Prompt] {
        guard let data = UserDefaults.standard.data(forKey: "prompts"),
              let list = try? JSONDecoder().decode([Prompt].self, from: data) else { return defaults }
        return list
    }
}

/// System-wide ⌃⌥Space to bring the app forward. Needs no accessibility permission.
@MainActor
enum HotKey {
    private static var registered = false

    static func register() {
        guard !registered else { return }
        registered = true
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                for window in NSApp.windows where window.canBecomeMain {
                    window.deminiaturize(nil)
                    window.makeKeyAndOrderFront(nil)
                }
            }
            return noErr
        }, 1, &event, nil, nil)
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey),
                            EventHotKeyID(signature: 0x43444B59, id: 1), GetApplicationEventTarget(), 0, &ref)
    }
}

/// Lets the user drag out a screen region; returns nil if cancelled.
func captureScreenRegion() async -> Data? {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
    defer { try? FileManager.default.removeItem(at: file) }
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", file.path]
        process.terminationHandler = { _ in done.resume() }
        do { try process.run() } catch { done.resume() }
    }
    return try? Data(contentsOf: file)
}
