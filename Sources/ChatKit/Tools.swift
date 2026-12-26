import Foundation

public struct ToolCall: Equatable, Sendable {
    public var id, name, arguments: String

    public init(id: String, name: String, arguments: String) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }
}

/// Tools the model may call. All are read-only.
public enum Tools {
    public static var definitions: [[String: Any]] {
        func tool(_ name: String, _ description: String, _ parameter: String?) -> [String: Any] {
            var schema: [String: Any] = ["type": "object", "properties": [String: Any]()]
            if let parameter {
                schema["properties"] = [parameter: ["type": "string"]]
                schema["required"] = [parameter]
            }
            return ["type": "function", "function": ["name": name, "description": description, "parameters": schema]]
        }
        return [
            tool("web_search", "Search the web for current information.", "query"),
            tool("fetch_url", "Read the text of a public web page.", "url"),
            tool("calculator", "Evaluate arithmetic: + - * / % ^, parentheses, sqrt, sin, cos, tan, ln, log, abs, pi, e.", "expression"),
            tool("current_time", "Get the current date, time and time zone.", nil),
        ]
    }

    /// Failures are returned as text so the model can react to them.
    public static func run(_ call: ToolCall, search: SearchConfig) async -> String {
        let args = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? [String: Any]
        func arg(_ name: String) -> String { args?[name] as? String ?? "" }
        do {
            switch call.name {
            case "web_search": return Web.describe(try await Web.search(arg("query"), config: search))
            case "fetch_url": return try await Web.fetch(arg("url"))
            case "calculator": return format(try Calculator.evaluate(arg("expression")))
            case "current_time":
                return Date().formatted(date: .complete, time: .complete)
            default: return "Error: unknown tool \(call.name)."
            }
        } catch {
            return "Error: \(error.localizedDescription)"
        }
    }

    static func format(_ x: Double) -> String {
        x.rounded() == x && abs(x) < 1e15 ? String(Int(x)) : String(x)
    }
}

/// Recursive-descent evaluator (NSExpression can crash on malformed input).
public enum Calculator {
    public static func evaluate(_ text: String) throws -> Double {
        var parser = Parser(chars: Array(text.lowercased().filter { !$0.isWhitespace && $0 != "," }))
        guard parser.chars.count < 500 else { throw APIError("Expression too long.") }
        let value = try parser.sum()
        guard parser.i == parser.chars.count, value.isFinite else { throw APIError("Invalid expression.") }
        return value
    }

    private struct Parser {
        let chars: [Character]
        var i = 0

        mutating func eat(_ c: Character) -> Bool {
            guard i < chars.count, chars[i] == c else { return false }
            i += 1
            return true
        }

        mutating func sum() throws -> Double {
            var v = try product()
            while true {
                if eat("+") { v += try product() } else if eat("-") { v -= try product() } else { return v }
            }
        }

        mutating func product() throws -> Double {
            var v = try unary()
            while true {
                if eat("*") { v *= try unary() }
                else if eat("/") { v /= try unary() }
                else if eat("%") { v = v.truncatingRemainder(dividingBy: try unary()) }
                else { return v }
            }
        }

        mutating func unary() throws -> Double {
            if eat("-") { return -(try unary()) }
            if eat("+") { return try unary() }
            let base = try atom()
            return eat("^") ? pow(base, try unary()) : base
        }

        mutating func atom() throws -> Double {
            if eat("(") {
                let v = try sum()
                guard eat(")") else { throw APIError("Missing ).") }
                return v
            }
            let start = i
            while i < chars.count, chars[i].isNumber || chars[i] == "." { i += 1 }
            if i > start, let v = Double(String(chars[start..<i])) { return v }
            while i < chars.count, chars[i].isLetter { i += 1 }
            let name = String(chars[start..<i])
            if name == "pi" { return .pi }
            if name == "e" { return M_E }
            let functions: [String: (Double) -> Double] = [
                "sqrt": { $0.squareRoot() }, "sin": { Foundation.sin($0) }, "cos": { Foundation.cos($0) },
                "tan": { Foundation.tan($0) }, "ln": { Foundation.log($0) }, "log": { log10($0) }, "abs": { Swift.abs($0) },
            ]
            guard let f = functions[name], i < chars.count, chars[i] == "(" else { throw APIError("Invalid expression.") }
            return f(try atom())
        }
    }
}
