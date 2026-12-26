import Foundation

public enum Block: Equatable, Sendable {
    case paragraph(String)
    case heading(Int, String)
    case code(language: String, String)
    case item(indent: Int, marker: String, String)
    case quote(String)
    case table([[String]])
    case rule
}

/// Small block-level Markdown parser; inline styling is left to AttributedString.
public enum Markdown {
    public static func parse(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        let lines = text.components(separatedBy: "\n")
        var i = 0

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }

        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)

            if t.hasPrefix("```") || t.hasPrefix("~~~") {
                flush()
                let fence = String(t.prefix(while: { $0 == t.first }))
                let language = t.dropFirst(fence.count).trimmingCharacters(in: .whitespaces)
                let indent = line.prefix(while: { $0 == " " }).count
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    let spaces = lines[i].prefix(while: { $0 == " " }).count
                    code.append(String(lines[i].dropFirst(min(indent, spaces))))
                    i += 1
                }
                blocks.append(.code(language: language, code.joined(separator: "\n")))
            } else if t.isEmpty {
                flush()
            } else if let m = t.wholeMatch(of: #/(#{1,6})\s+(.*)/#) {
                flush()
                blocks.append(.heading(m.1.count, String(m.2)))
            } else if t.wholeMatch(of: #/(-{3,}|\*{3,}|_{3,})/#) != nil {
                flush()
                blocks.append(.rule)
            } else if t.hasPrefix("|"), i + 1 < lines.count, isSeparator(lines[i + 1]) {
                flush()
                var rows = [cells(t)]
                i += 2
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(lines[i]))
                    i += 1
                }
                blocks.append(.table(rows))
                continue
            } else if let m = line.wholeMatch(of: #/(\s*)([-*+]|\d+[.)])\s+(.*)/#) {
                flush()
                let marker = m.2.first?.isNumber == true ? String(m.2) : "•"
                blocks.append(.item(indent: m.1.count / 2, marker: marker, String(m.3)))
            } else if t.hasPrefix(">") {
                flush()
                let body = String(t.dropFirst()).trimmingCharacters(in: .whitespaces)
                if case .quote(let previous) = blocks.last {
                    blocks[blocks.count - 1] = .quote(previous + "\n" + body)
                } else {
                    blocks.append(.quote(body))
                }
            } else {
                paragraph.append(line)
            }
            i += 1
        }
        flush()
        return blocks
    }

    private static func isSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.contains("-") && t.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(_ line: String) -> [String] {
        var t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") { t.removeLast() }
        return t.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Splits models' inline <think>…</think> output from the answer.
    public static func splitThinking(_ text: String) -> (thinking: String, answer: String) {
        let trimmed = text.drop(while: \.isWhitespace)
        guard trimmed.hasPrefix("<think>") else { return ("", text) }
        let body = trimmed.dropFirst("<think>".count)
        guard let end = body.range(of: "</think>") else { return (String(body), "") }
        return (String(body[..<end.lowerBound]), String(body[end.upperBound...].drop(while: \.isWhitespace)))
    }
}
