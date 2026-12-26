import SwiftUI
import ImagePlayground
import ChatKit

struct ChatView: View {
    @Environment(AppState.self) private var state
    let id: UUID
    @State private var showSettings = false
    @State private var dropping = false
    @State private var playground = false

    var body: some View {
        @Bindable var state = state
        if let chat = state.conversations.first(where: { $0.id == id }) {
            VStack(spacing: 0) {
                if chat.messages.isEmpty {
                    empty
                } else {
                    transcript(chat)
                }
                if let pending = state.approvals[id] { ApprovalCard(id: id, request: pending.request) }
                ComposerView(id: id, openPlayground: { playground = true })
            }
            .navigationTitle(chat.title)
            .modifier(PlaygroundSheet(isPresented: $playground, concept: state.drafts[id] ?? "") {
                state.addPlaygroundImage($0)
            })
            .onChange(of: state.selection) { state.stopListening(); state.stopSpeaking() }
            .toolbar {
                ToolbarItem {
                    Button { state.showModels.toggle() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "cpu")
                            Text(state.model(for: chat) ?? "Choose model").lineLimit(1).frame(maxWidth: 260)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                    }
                    .help("Choose model (⇧⌘M)")
                    .popover(isPresented: $state.showModels, arrowEdge: .bottom) { ModelPicker(chat: chat) }
                }
                ToolbarItem {
                    Button { showSettings.toggle() } label: { Image(systemName: "slider.horizontal.3") }
                        .help("System prompt and parameters")
                        .popover(isPresented: $showSettings, arrowEdge: .bottom) { ChatSettings(id: id) }
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                state.attach(urls.filter(\.isFileURL))
                return true
            } isTargeted: { dropping = $0 }
            .overlay {
                if dropping {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                        .padding(8)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label(state.connections.isEmpty ? "Add a connection" : "Start a conversation",
                  systemImage: state.connections.isEmpty ? "network" : "bubble.left.and.bubble.right")
        } description: {
            Text(state.connections.isEmpty
                 ? "Enter the base URL and API key of any OpenAI-compatible server."
                 : "Type a message below. Drop or paste files to attach them.")
        } actions: {
            if state.connections.isEmpty {
                Button("Add Connection") { state.openSettings() }.buttonStyle(.borderedProminent)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func transcript(_ chat: Conversation) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(chat.messages) { m in
                    MessageView(message: m,
                                streaming: state.streams[id] != nil && m.id == chat.messages.last?.id,
                                isLast: m.id == chat.messages.last?.id)
                        .equatable()
                }
            }
            .padding(20)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.bottom)
    }
}

struct ModelPicker: View {
    @Environment(AppState.self) private var state
    let chat: Conversation
    @State private var search = ""

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search models", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(10)
            List {
                ForEach(state.connections) { connection in
                    Section {
                        if let error = state.modelErrors[connection.id] {
                            Text(error).font(.caption).foregroundStyle(.red)
                        }
                        ForEach(matches(connection.id), id: \.self) { model in
                            row(model, connection)
                        }
                        // Lets servers without a /models endpoint still be used.
                        if !search.isEmpty, !matches(connection.id).contains(search) {
                            Button("Use “\(search)”") { pick(search, connection) }.buttonStyle(.plain)
                        }
                    } header: {
                        HStack {
                            Text(connection.name)
                            Spacer()
                            if state.loading.contains(connection.id) {
                                ProgressView().controlSize(.mini)
                            } else {
                                Button { state.refreshModels(connection) } label: { Image(systemName: "arrow.clockwise") }
                                    .buttonStyle(.borderless)
                                    .help("Refresh models")
                            }
                        }
                    }
                }
            }
            if state.connections.isEmpty {
                Button("Add Connection") {
                    state.showModels = false
                    state.openSettings()
                }
                .padding()
            }
        }
        .frame(width: 360, height: 420)
    }

    private func matches(_ id: UUID) -> [String] {
        let all = state.models[id] ?? []
        return search.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(search) }
    }

    private func row(_ model: String, _ connection: Connection) -> some View {
        Button { pick(model, connection) } label: {
            HStack {
                Text(model).lineLimit(1)
                Spacer()
                if state.connection(for: chat)?.id == connection.id, state.model(for: chat) == model {
                    Image(systemName: "checkmark")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ model: String, _ connection: Connection) {
        state.choose(model, on: connection)
        state.showModels = false
    }
}

struct ChatSettings: View {
    @Environment(AppState.self) private var state
    let id: UUID

    var body: some View {
        if let chat = state.conversations.first(where: { $0.id == id }) {
            Form {
                Section("System prompt") {
                    TextEditor(text: Binding(get: { chat.systemPrompt },
                                             set: { v in state.update(id) { $0.systemPrompt = v } }))
                        .font(.body)
                        .frame(height: 110)
                    Button("Use as default for new chats") {
                        UserDefaults.standard.set(chat.systemPrompt, forKey: "defaultSystemPrompt")
                    }
                }
                Section("Parameters") {
                    Toggle("Custom temperature", isOn: Binding(
                        get: { chat.temperature != nil },
                        set: { on in state.update(id) { $0.temperature = on ? 0.7 : nil } }))
                    if let t = chat.temperature {
                        Slider(value: Binding(get: { t }, set: { v in state.update(id) { $0.temperature = v } }),
                               in: 0...2, step: 0.1) { Text(t, format: .number.precision(.fractionLength(1))) }
                    }
                    TextField("Max tokens", value: Binding(
                        get: { chat.maxTokens },
                        set: { v in state.update(id) { $0.maxTokens = v.flatMap { $0 > 0 ? $0 : nil } } }),
                        format: .number, prompt: Text("Server default"))
                    TextField("Context limit", value: Binding(
                        get: { chat.contextLimit },
                        set: { v in state.update(id) { $0.contextLimit = v.flatMap { $0 >= 1000 ? $0 : nil } } }),
                        format: .number, prompt: Text("Auto-detect"))
                    TextField("Extra JSON", text: Binding(
                        get: { chat.extraParams ?? "" },
                        set: { v in state.update(id) { $0.extraParams = v.isEmpty ? nil : v } }),
                        prompt: Text("{\"top_p\": 0.9}"))
                }
            }
            .formStyle(.grouped)
            .frame(width: 380, height: 420)
        }
    }
}

/// Apple's on-device image generator, where the Mac supports it.
struct PlaygroundSheet: ViewModifier {
    @Binding var isPresented: Bool
    let concept: String
    let onImage: (URL) -> Void

    func body(content: Content) -> some View {
        if #available(macOS 15.1, *) {
            content.imagePlaygroundSheet(isPresented: $isPresented, concept: concept, onCompletion: onImage)
        } else {
            content
        }
    }
}

struct ApprovalCard: View {
    @Environment(AppState.self) private var state
    let id: UUID
    let request: ApprovalRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("The model wants to use \(request.tool)", systemImage: "hand.raised.fill").bold()
            ScrollView {
                Text(request.detail).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 160)
            HStack {
                Spacer()
                Button("Deny", role: .destructive) { state.answer(id, .deny) }
                Button("Always allow in this chat") { state.answer(id, .always) }
                Button("Allow once") { state.answer(id, .once) }.buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.6)))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: 850)
    }
}
