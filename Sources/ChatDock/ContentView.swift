import SwiftUI
import ChatKit

struct ContentView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            if let id = state.selection {
                ChatView(id: id).id(id)
            }
        }
        .sheet(isPresented: $state.showSettings) { SettingsView() }
        .alert("Kambu", isPresented: Binding(get: { state.alert != nil }, set: { if !$0 { state.alert = nil } })) {
            Button("OK") {}
        } message: {
            Text(state.alert ?? "")
        }
    }
}

struct SidebarView: View {
    @Environment(AppState.self) private var state
    @State private var search = ""
    @State private var renaming: UUID?
    @State private var name = ""

    private var filtered: [Conversation] {
        guard !search.isEmpty else { return state.conversations }
        return state.conversations.filter { c in
            c.title.localizedCaseInsensitiveContains(search)
                || c.messages.contains { $0.content.localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        @Bindable var state = state
        let all = filtered
        List(selection: $state.selection) {
            section("Pinned", all.filter(\.pinned))
            section("Chats", all.filter { !$0.pinned })
        }
        .searchable(text: $search, placement: .sidebar, prompt: "Search chats")
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button { state.openSettings() } label: { Label("Settings", systemImage: "gearshape") }
                Spacer()
                Button { state.newChat() } label: { Image(systemName: "square.and.pencil") }
                    .help("New chat (⌘N)")
            }
            .buttonStyle(.borderless)
            .padding(10)
        }
        .alert("Rename chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let id = renaming, !name.isEmpty { state.update(id) { $0.title = name } }
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [Conversation]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { c in
                    HStack {
                        Text(c.title).lineLimit(1)
                        Spacer()
                        if state.streams[c.id] != nil { ProgressView().controlSize(.mini) }
                    }
                    .tag(c.id)
                    .contextMenu {
                        Button("Rename") { name = c.title; renaming = c.id }
                        Button(c.pinned ? "Unpin" : "Pin") { state.update(c.id) { $0.pinned.toggle() } }
                        Button("Export as Markdown…") { state.export(c) }
                        Divider()
                        Button("Delete", role: .destructive) { state.delete(c.id) }
                    }
                }
            }
        }
    }
}
