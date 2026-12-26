import SwiftUI

@main
struct ChatDockApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var state = AppState()

    var body: some Scene {
        Window("Kambu", id: "main") {
            ContentView()
                .environment(state)
                .frame(minWidth: 760, minHeight: 480)
                .onAppear { delegate.state = state; HotKey.register() }
        }
        .defaultSize(width: 1100, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Chat") { state.newChat() }.keyboardShortcut("n")
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { state.openSettings() }.keyboardShortcut(",")
            }
            CommandMenu("Chat") {
                Button("Stop Generating") { state.stop() }
                    .keyboardShortcut(".")
                    .disabled(!state.isStreaming)
                Button("Voice Chat") { state.toggleVoice(conversation: true) }.keyboardShortcut("v", modifiers: [.command, .shift])
                Button("Dictate") { state.toggleVoice(conversation: false) }.keyboardShortcut("d")
                Button("Stop Speaking") { state.stopSpeaking() }.keyboardShortcut(".", modifiers: [.command, .shift])
                Divider()
                Button("Regenerate Response") { state.regenerate() }
                    .keyboardShortcut("r")
                    .disabled(state.isStreaming || state.current?.messages.isEmpty != false)
                Button("Choose Model…") { state.showModels = true }.keyboardShortcut("m", modifiers: [.command, .shift])
                Button("Export as Markdown…") { state.current.map(state.export) }
                    .keyboardShortcut("e")
                    .disabled(state.current?.messages.isEmpty != false)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var state: AppState?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // Keep partial replies if the app quits mid-stream.
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { state?.saveAll() }
    }
}
