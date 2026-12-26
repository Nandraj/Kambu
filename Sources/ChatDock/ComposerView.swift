import SwiftUI
import ChatKit

struct ComposerView: View {
    @Environment(AppState.self) private var state
    let id: UUID
    let openPlayground: () -> Void
    @State private var height: CGFloat = 22

    var body: some View {
        let attachments = state.pending[id] ?? []
        let draft = state.drafts[id] ?? ""
        let streaming = state.streams[id] != nil

        let chat = state.conversations.first { $0.id == id }
        let suggestions = draft.hasPrefix("/") && !draft.contains(" ")
            ? state.prompts.filter { !$0.command.isEmpty && $0.command.hasPrefix(draft.dropFirst().lowercased()) } : []

        VStack(alignment: .leading, spacing: 8) {
            ForEach(suggestions) { p in
                Button { state.drafts[id] = p.text } label: {
                    HStack {
                        Text("/\(p.command)").bold()
                        Text(p.text).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                mode("Web", "globe", on: chat?.webSearch == true, help: "Search the web before answering") {
                    state.update(id) { $0.webSearch = $0.webSearch != true }
                }
                mode("Tools", "wrench.and.screwdriver", on: chat?.toolsEnabled == true,
                     help: "Let the model search, read pages, calculate and check the time") {
                    state.update(id) { $0.toolsEnabled = $0.toolsEnabled != true }
                }
                mode("Image", "photo", on: state.imageMode, help: "Generate an image from your message") {
                    state.imageMode.toggle()
                }
                if let path = chat?.workspace {
                    Menu {
                        Button("Change folder…") { state.chooseWorkspace() }
                        Button("Turn agent off") { state.update(id) { $0.workspace = nil; $0.autoApprove = nil } }
                    } label: { Label(URL(fileURLWithPath: path).lastPathComponent, systemImage: "folder.fill") }
                        .fixedSize()
                        .help(path)
                    Picker("Permission", selection: Binding(
                        get: { chat?.autoApprove == true },
                        set: { v in state.update(id) { $0.autoApprove = v } })) {
                        Text("Ask first").tag(false)
                        Text("Auto (sandbox)").tag(true)
                    }
                    .labelsHidden()
                    .fixedSize()
                    .help("Auto: edits files and runs commands without asking; commands get no network and can only write inside the folder")
                } else {
                    mode("Agent", "folder.badge.gearshape", on: false, help: "Let the model read, edit and run code in a folder") {
                        state.chooseWorkspace()
                    }
                }
                Spacer()
                if state.voiceChat { Text("Voice chat on").font(.caption).foregroundStyle(.secondary) }
            }
            if !attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(attachments) { a in
                            AttachmentChip(attachment: a) { state.pending[id]?.removeAll { $0.id == a.id } }
                        }
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 10) {
                Menu {
                    Button("Attach Files…", systemImage: "paperclip", action: chooseFiles)
                    Button("Capture Screen Region", systemImage: "camera.viewfinder") { state.captureScreenshot() }
                    Button("Image Playground…", systemImage: "apple.image.playground", action: openPlayground)
                } label: { Image(systemName: "plus.circle").font(.title2) }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Attach files, screenshot or image")

                InputView(text: Binding(get: { draft }, set: { state.drafts[id] = $0 }),
                          height: $height,
                          onSend: state.send,
                          onFiles: state.attach,
                          onImage: state.attachImage)
                    .frame(height: height)
                    .overlay(alignment: .topLeading) {
                        if draft.isEmpty {
                            Text(state.imageMode ? "Describe the image" : "Message  (/ for prompts, ⇧↩ new line)")
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 5)
                                .padding(.top, 3)
                                .allowsHitTesting(false)
                        }
                    }

                Button { state.toggleVoice(conversation: false) } label: {
                    Image(systemName: state.listening ? "mic.fill" : "mic").font(.title3)
                        .foregroundStyle(state.listening ? Color.red : Color.secondary)
                }
                .buttonStyle(.borderless)
                .help("Dictate (⌘D)")

                Button { state.toggleVoice(conversation: true) } label: {
                    Image(systemName: "waveform").font(.title3)
                        .foregroundStyle(state.voiceChat ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.borderless)
                .help("Voice chat (⇧⌘V)")

                Button { streaming ? state.stop() : state.send() } label: {
                    Image(systemName: streaming ? "stop.circle.fill" : "arrow.up.circle.fill").font(.title)
                }
                .buttonStyle(.borderless)
                .disabled(!streaming && draft.isEmpty && attachments.isEmpty)
                .help(streaming ? "Stop (⌘.)" : "Send (↩)")
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 18))
        .padding([.horizontal, .bottom], 14)
        .frame(maxWidth: 850)
        .frame(maxWidth: .infinity)
    }

    private func mode(_ title: String, _ icon: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.caption)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(on ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK { state.attach(panel.urls) }
    }
}

/// NSTextView wrapper: Return sends, Shift-Return breaks the line, files and images can be pasted.
struct InputView: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    let onSend: () -> Void
    let onFiles: ([URL]) -> Void
    let onImage: (Data) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        // Called on the subclass so the document view is a PasteTextView with correct sizing.
        let scroll = PasteTextView.scrollableTextView()
        guard let view = scroll.documentView as? PasteTextView else { return scroll }
        view.delegate = context.coordinator
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .labelColor
        view.textContainerInset = NSSize(width: 0, height: 3)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? PasteTextView else { return }
        view.onFiles = onFiles
        view.onImage = onImage
        if view.string != text { view.string = text }
        DispatchQueue.main.async { context.coordinator.measure(view) }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: InputView
        init(_ parent: InputView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            measure(view)
        }

        func measure(_ view: NSTextView) {
            guard let container = view.textContainer, let layout = view.layoutManager else { return }
            layout.ensureLayout(for: container)
            let wanted = min(max(layout.usedRect(for: container).height + 6, 22), 180)
            if abs(parent.height - wanted) > 0.5 { parent.height = wanted }
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                view.insertNewlineIgnoringFieldEditor(nil)
            } else {
                parent.onSend()
            }
            return true
        }
    }
}

final class PasteTextView: NSTextView {
    var onFiles: (([URL]) -> Void)?
    var onImage: ((Data) -> Void)?

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        super.readablePasteboardTypes + [.fileURL, .png, .tiff]
    }

    override func paste(_ sender: Any?) {
        if !take(NSPasteboard.general) { super.paste(sender) }
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        take(sender.draggingPasteboard) || super.performDragOperation(sender)
    }

    private func take(_ board: NSPasteboard) -> Bool {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if let urls = board.readObjects(forClasses: [NSURL.self], options: options) as? [URL], !urls.isEmpty {
            onFiles?(urls)
            return true
        }
        // Rich text often carries an image too; only take pure images.
        if board.string(forType: .string) == nil, let data = board.data(forType: .png) ?? board.data(forType: .tiff) {
            onImage?(data)
            return true
        }
        return false
    }
}
