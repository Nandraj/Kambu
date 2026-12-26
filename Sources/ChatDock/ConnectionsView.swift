import SwiftUI
import ChatKit

struct ConnectionsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var editing = UUID()
    @State private var name = ""
    @State private var url = ""
    @State private var key = ""
    @State private var status = ""
    @State private var failed = false
    @State private var keyLoading = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(state.connections, selection: Binding(get: { editing }, set: { id in
                    if let c = state.connections.first(where: { $0.id == id }) { load(c) }
                })) { c in
                    Text(c.name).tag(c.id)
                }
                Button { reset() } label: { Label("New", systemImage: "plus") }
                    .buttonStyle(.borderless)
                    .padding(.top, 8)
                Button("Find local servers") {
                    Task {
                        status = "Looking…"
                        failed = false
                        status = await state.findLocalServers()
                    }
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
            .frame(width: 160)
            Divider()
            VStack {
                Form {
                    TextField("Name", text: $name, prompt: Text("My server"))
                    TextField("Base URL", text: $url, prompt: Text("http://127.0.0.1:4141/v1"))
                    SecureField("API key", text: $key, prompt: Text("Leave empty if not required"))
                    if !status.isEmpty {
                        Text(status).font(.callout).foregroundStyle(failed ? .red : .green).textSelection(.enabled)
                    }
                }
                .formStyle(.grouped)
                HStack {
                    if let c = state.connections.first(where: { $0.id == editing }) {
                        Button("Delete", role: .destructive) { state.remove(c); reset() }
                    }
                    Spacer()
                    Button("Test") { Task { await test() } }.disabled(url.isEmpty)
                    Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Save") { save() }.keyboardShortcut(.defaultAction).disabled(url.isEmpty || keyLoading)
                }
                .padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if let c = state.connections.first { load(c) } }
    }

    private func load(_ c: Connection) {
        editing = c.id
        name = c.name
        url = c.baseURL
        key = ""
        status = ""
        keyLoading = true
        Task {
            let stored = await state.key(for: c.id)
            if editing == c.id {
                if key.isEmpty { key = stored }
                keyLoading = false
            }
        }
    }

    private func reset() {
        editing = UUID()
        name = ""
        url = ""
        key = ""
        status = ""
        keyLoading = false
    }

    private func test() async {
        status = "Connecting…"
        failed = false
        do {
            let models = try await APIClient(baseURL: url, apiKey: key).models()
            status = "Connected. \(models.count) models found."
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }

    private func save() {
        do {
            let normalized = try APIClient.normalize(url)
            let title = name.isEmpty ? (normalized.host ?? "Server") : name
            state.save(Connection(id: editing, name: title, baseURL: normalized.absoluteString), key: key)
            url = normalized.absoluteString
            name = title
            Task { await test() }
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }
}
