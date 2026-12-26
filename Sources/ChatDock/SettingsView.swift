import SwiftUI
import ChatKit

struct SettingsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        TabView(selection: $state.settingsTab) {
            ConnectionsView().tabItem { Text("Connections") }.tag(0)
            SearchSettings().tabItem { Text("Web search") }.tag(1)
            ImageSettings().tabItem { Text("Media models") }.tag(2)
            VoiceSettings().tabItem { Text("Voice") }.tag(3)
            PromptSettings().tabItem { Text("Prompts") }.tag(4)
            AgentSettings().tabItem { Text("Agent & MCP") }.tag(5)
        }
        .padding(.top, 10)
        .frame(width: 660, height: 390)
    }
}

/// Close button shared by the simple tabs.
private struct CloseBar: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Spacer()
            Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
        }
        .padding(12)
    }
}

struct SearchSettings: View {
    @Environment(AppState.self) private var state
    @AppStorage("search.provider") private var provider = SearchConfig.Provider.duckduckgo.rawValue
    @AppStorage("search.searxng") private var searxng = ""
    @State private var key = ""
    @State private var status = ""

    private var needsKey: Bool { ["Brave", "Tavily"].contains(provider) }

    var body: some View {
        VStack {
            Form {
                Picker("Provider", selection: $provider) {
                    ForEach(SearchConfig.Provider.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                }
                if needsKey {
                    SecureField("API key", text: $key)
                    Button("Save key") { state.saveSearchKey(key, provider: provider); status = "Saved." }
                }
                if provider == "SearXNG" {
                    TextField("Server URL", text: $searxng, prompt: Text("http://localhost:8888"))
                }
                Button("Test search") {
                    Task {
                        status = "Searching…"
                        do {
                            let results = try await Web.search("latest macOS version", config: await state.searchConfig())
                            status = "Works: \(results.count) results. First: \(results[0].title)"
                        } catch { status = error.localizedDescription }
                    }
                }
                if !status.isEmpty { Text(status).font(.callout).textSelection(.enabled) }
                Text("DuckDuckGo needs no key but may rate limit. Search text is sent to the provider.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            CloseBar()
        }
        .task(id: provider) {
            status = ""
            key = needsKey ? await state.searchKey(provider) : ""
        }
    }
}

struct ImageSettings: View {
    @Environment(AppState.self) private var state
    @AppStorage("image.connection") private var connection = ""
    @AppStorage("image.model") private var model = ""
    @AppStorage("speech.model") private var speech = ""
    @AppStorage("speech.voice") private var voice = ""
    @AppStorage("transcribe.model") private var transcribe = ""

    var body: some View {
        VStack {
            Form {
                Picker("Connection", selection: $connection) {
                    Text("Choose…").tag("")
                    ForEach(state.connections) { Text($0.name).tag($0.id.uuidString) }
                }
                TextField("Image model", text: $model, prompt: Text("e.g. gpt-image-1"))
                TextField("Speech model", text: $speech, prompt: Text("e.g. tts-1 (optional)"))
                TextField("Voice", text: $voice, prompt: Text("alloy"))
                TextField("Transcription model", text: $transcribe, prompt: Text("e.g. whisper-1; empty = on this Mac"))
                Text("Uses the server's OpenAI-style /images and /audio endpoints. Models with Tools or Agent on can call them.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            CloseBar()
        }
    }
}

struct VoiceSettings: View {
    @AppStorage("voice.autoSend") private var autoSend = true
    @AppStorage("voice.readReplies") private var readReplies = false

    var body: some View {
        VStack {
            Form {
                Toggle("Send automatically when I pause speaking", isOn: $autoSend)
                Toggle("Read every reply aloud", isOn: $readReplies)
                Text("Voice chat (waveform button) listens, sends, reads the reply, then listens again.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            CloseBar()
        }
    }
}

struct PromptSettings: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack {
            List {
                ForEach($state.prompts) { $prompt in
                    HStack(alignment: .top) {
                        Text("/")
                        TextField("command", text: $prompt.command).frame(width: 110)
                        TextField("Prompt text", text: $prompt.text, axis: .vertical).lineLimit(1...4)
                        Button { state.prompts.removeAll { $0.id == prompt.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                    }
                }
            }
            HStack {
                Button("Add prompt") { state.prompts.append(Prompt(command: "", text: "")) }
                Spacer()
                Text("Type / in the message box to use one.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            CloseBar()
        }
    }
}

struct AgentSettings: View {
    @Environment(AppState.self) private var state
    @State private var config = ""
    @State private var memory = ""
    @State private var status = ""

    private static let example = #"{"mcpServers":{"codegraph":{"command":"codegraph","args":["serve","--mcp"]}}}"#

    var body: some View {
        VStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 6) {
            Text("MCP servers (JSON). These run programs on your Mac; add only ones you trust.").font(.caption)
            TextEditor(text: $config).font(.system(.caption, design: .monospaced))
            HStack {
                Button("Insert example") { config = Self.example }.disabled(!config.isEmpty)
                Button("Save & connect") {
                    do {
                        _ = try MCPServer.parse(config)
                        try config.write(to: state.mcpFile, atomically: true, encoding: .utf8)
                        status = "Connecting…"
                        Task { await state.reloadMCP(); status = state.mcpStatus }
                    } catch { status = error.localizedDescription }
                }
                Text(status).font(.caption).lineLimit(3).textSelection(.enabled)
            }
            Text("Memory: notes the model saved, added to every agent chat.").font(.caption)
            TextEditor(text: $memory).font(.caption).frame(height: 70)
                .onChange(of: memory) { try? memory.write(to: state.memoryFile, atomically: true, encoding: .utf8) }
        }
        .padding(.horizontal, 14)
        .onAppear {
            config = (try? String(contentsOf: state.mcpFile, encoding: .utf8)) ?? ""
            memory = (try? String(contentsOf: state.memoryFile, encoding: .utf8)) ?? ""
        }
        CloseBar()
        }
    }
}
