import SwiftUI
import AVFoundation
import ChatKit

struct MessageView: View, Equatable {
    @Environment(AppState.self) private var state
    let message: Message
    let streaming: Bool
    let isLast: Bool
    @State private var hovering = false

    // Skips re-rendering finished messages while another one streams.
    nonisolated static func == (a: MessageView, b: MessageView) -> Bool {
        a.message == b.message && a.streaming == b.streaming && a.isLast == b.isLast
    }

    var body: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
            if message.role == .user {
                user
            } else {
                assistant
            }
            actions.opacity(hovering && !streaming ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var user: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(message.attachments) { AttachmentChip(attachment: $0) }
            if !message.content.isEmpty {
                Text(message.content)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(.leading, 80)
    }

    private var assistant: some View {
        let split = Markdown.splitThinking(message.content)
        let thinking = message.reasoning + split.thinking
        return VStack(alignment: .leading, spacing: 8) {
            Text(message.model ?? "Assistant").font(.caption.bold()).foregroundStyle(.secondary)
            if !thinking.isEmpty {
                DisclosureGroup("Thinking") {
                    Text(thinking).font(.callout).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(.secondary)
            }
            ForEach(message.toolRuns ?? []) { ToolRunView(run: $0) }
            MarkdownView(text: split.answer)
            ForEach(message.attachments) { a in
                if a.kind == .audio { AudioPlayerView(attachment: a) } else { GeneratedImage(attachment: a) }
            }
            if streaming { ProgressView().controlSize(.small) }
            if let error = message.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { copy(message.content) } label: { Image(systemName: "doc.on.doc") }.help("Copy")
            if message.role == .user {
                Button { state.edit(message) } label: { Image(systemName: "pencil") }
                    .help("Edit and resend (removes later messages)")
            } else if isLast {
                Button { state.regenerate() } label: { Image(systemName: "arrow.clockwise") }.help("Regenerate (⌘R)")
            }
            if message.role == .assistant, !message.content.isEmpty {
                Button { state.speak(message.content) } label: { Image(systemName: "speaker.wave.2") }.help("Read aloud")
                Button { state.stopSpeaking() } label: { Image(systemName: "speaker.slash") }.help("Stop speaking")
            }
            Button { state.fork(at: message) } label: { Image(systemName: "arrow.triangle.branch") }
                .help("Fork chat from here")
            if let tokens = message.tokens { Text("\(tokens) tokens").font(.caption) }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }
}

@MainActor
func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

struct AttachmentChip: View {
    let attachment: Attachment
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            if attachment.kind == .image, let image = attachment.data.flatMap(NSImage.init(data:)) {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(systemName: "doc.text")
            }
            Text(attachment.name).font(.caption).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 220).fixedSize(horizontal: true, vertical: false)
            if let onRemove {
                Button(action: onRemove) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .help("Remove")
            }
        }
        .padding(6)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct MarkdownView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Markdown.parse(text).enumerated()), id: \.offset) { _, block in
                view(block)
            }
        }
        .textSelection(.enabled)
    }

    private func inline(_ s: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return Text((try? AttributedString(markdown: s, options: options)) ?? AttributedString(s))
    }

    @ViewBuilder
    private func view(_ block: Block) -> some View {
        switch block {
        case .paragraph(let s):
            inline(s).lineSpacing(3)
        case .heading(let level, let s):
            inline(s).font(level == 1 ? .title : level == 2 ? .title2 : .headline).bold().padding(.top, 4)
        case .code(let language, let code):
            CodeBlock(language: language, code: code)
        case .item(let indent, let marker, let s):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker).foregroundStyle(.secondary)
                inline(s)
            }
            .padding(.leading, CGFloat(indent) * 16 + 4)
        case .quote(let s):
            inline(s).foregroundStyle(.secondary)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(.tertiary).frame(width: 3) }
        case .table(let rows):
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                inline(cell).bold(index == 0)
                            }
                        }
                        if index == 0 { Divider() }
                    }
                }
                .padding(10)
            }
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
        case .rule:
            Divider()
        }
    }
}

struct CodeBlock: View {
    let language: String
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language).foregroundStyle(.secondary)
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    copy(code)
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                }
                .buttonStyle(.borderless)
            }
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            Divider()
            ScrollView(.horizontal) {
                Text(code).font(.system(.callout, design: .monospaced)).padding(10)
            }
        }
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct ToolRunView: View {
    let run: ToolRun

    private var summary: String {
        let args = (try? JSONSerialization.jsonObject(with: Data(run.input.utf8))) as? [String: Any]
        let keys = ["path", "command", "query", "url", "pattern", "task", "prompt", "expression"]
        return keys.lazy.compactMap { args?[$0] as? String }.first ?? ""
    }

    var body: some View {
        DisclosureGroup {
            ScrollView {
                Text(run.output).font(.caption).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 180)
        } label: {
            Label("\(run.name.replacingOccurrences(of: "_", with: " "))  \(summary)",
                  systemImage: run.output.hasPrefix("Error:") ? "exclamationmark.triangle" : "wrench.and.screwdriver")
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
    }
}

struct GeneratedImage: View {
    let attachment: Attachment

    var body: some View {
        if let data = attachment.data, let image = NSImage(data: data) {
            VStack(alignment: .leading, spacing: 4) {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: 420, maxHeight: 420, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Button("Save image…") {
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = attachment.mime == "image/jpeg" ? "image.jpg" : "image.png"
                    if panel.runModal() == .OK, let url = panel.url { try? data.write(to: url) }
                }
                .buttonStyle(.link)
            }
        }
    }
}

struct AudioPlayerView: View {
    let attachment: Attachment
    @State private var player: AVAudioPlayer?

    var body: some View {
        HStack {
            Button("Play", systemImage: "play.fill") {
                player = attachment.data.flatMap { try? AVAudioPlayer(data: $0) }
                player?.play()
            }
            Button("Stop", systemImage: "stop.fill") { player?.stop() }
            Button("Save…") {
                let panel = NSSavePanel()
                panel.nameFieldStringValue = attachment.name
                if panel.runModal() == .OK, let url = panel.url { try? attachment.data?.write(to: url) }
            }
        }
    }
}
