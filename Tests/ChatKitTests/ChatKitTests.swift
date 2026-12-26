import XCTest
@testable import ChatKit

final class ChatKitTests: XCTestCase {
    func testNormalizeURL() throws {
        func n(_ s: String) throws -> String { try APIClient.normalize(s).absoluteString }
        XCTAssertEqual(try n("127.0.0.1:4141"), "http://127.0.0.1:4141/v1")
        XCTAssertEqual(try n("api.example.com"), "https://api.example.com/v1")
        XCTAssertEqual(try n(" http://x.test/api/v1/ "), "http://x.test/api/v1")
        XCTAssertEqual(try n("http://x.test/v1/chat/completions"), "http://x.test/v1")
        XCTAssertThrowsError(try n(""))
        XCTAssertThrowsError(try n("ftp://x.test"))
    }

    func testModelLists() throws {
        XCTAssertEqual(try APIClient.parseModels(Data(#"{"data":[{"id":"b"},{"id":"a"}]}"#.utf8)), ["a", "b"])
        XCTAssertEqual(try APIClient.parseModels(Data(#"[{"name":"m"}]"#.utf8)), ["m"])
        XCTAssertThrowsError(try APIClient.parseModels(Data("<html>".utf8)))
    }

    func testEvents() throws {
        func e(_ s: String) throws -> [StreamEvent] { try APIClient.events(from: Data(s.utf8)) }
        XCTAssertEqual(try e(#"{"choices":[{"delta":{"content":"hi"}}]}"#), [.content("hi")])
        XCTAssertEqual(try e(#"{"choices":[{"delta":{"reasoning_content":"r"}}]}"#), [.reasoning("r")])
        XCTAssertEqual(try e(#"{"choices":[],"usage":{"total_tokens":7}}"#), [.tokens(7)])
        XCTAssertThrowsError(try e(#"{"error":{"message":"nope"}}"#))
    }

    func testRequestBody() throws {
        var c = Conversation()
        c.systemPrompt = "be brief"
        let files = [Attachment(name: "a.txt", kind: .text, text: "hello"),
                     Attachment(name: "p.png", kind: .image, data: Data([1]), mime: "image/png")]
        let body = APIClient.body(model: "m", conversation: c,
                                  history: [Message(role: .user, content: "q", attachments: files),
                                            Message(role: .assistant, content: "")])
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 2)  // system + user; the empty reply is dropped
        let parts = try XCTUnwrap(messages[1]["content"] as? [[String: Any]])
        XCTAssertTrue((parts[0]["text"] as? String)?.contains("<file name=\"a.txt\">\nhello") == true)
        XCTAssertEqual(parts[1]["type"] as? String, "image_url")
        XCTAssertNil(body["temperature"])
    }

    func testMarkdown() {
        let blocks = Markdown.parse("# T\n\ntext\n- a\n```swift\nlet x = 1\n\n# no\n```\n|a|b|\n|-|-|\n|1|2|\n> q")
        XCTAssertEqual(blocks, [
            .heading(1, "T"), .paragraph("text"), .item(indent: 0, marker: "•", "a"),
            .code(language: "swift", "let x = 1\n\n# no"), .table([["a", "b"], ["1", "2"]]), .quote("q"),
        ])
        XCTAssertEqual(Markdown.parse("```\nopen"), [.code(language: "", "open")])
        XCTAssertEqual(Markdown.splitThinking("<think>a</think>\nb").answer, "b")
    }

    func testAttachmentsAndStorage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = Storage(root: dir)

        let text = dir.appendingPathComponent("n.md")
        try "note".write(to: text, atomically: true, encoding: .utf8)
        XCTAssertEqual(try AttachmentLoader.load(text).text, "note")
        let binary = dir.appendingPathComponent("b.bin")
        try Data([0, 1, 2]).write(to: binary)
        XCTAssertThrowsError(try AttachmentLoader.load(binary))

        var c = Conversation()
        c.messages = [Message(role: .user, content: "hi")]
        try storage.save(c)
        XCTAssertEqual(storage.loadConversations().first?.messages.first?.content, "hi")
        storage.delete(c.id)
        XCTAssertTrue(storage.loadConversations().isEmpty)
    }

    func testCalculator() throws {
        XCTAssertEqual(try Calculator.evaluate("2+3*4"), 14)
        XCTAssertEqual(try Calculator.evaluate("-2^2"), -4)
        XCTAssertEqual(try Calculator.evaluate("sqrt(16) + (1,000 % 7)"), 10)
        for bad in ["", "1/0", "2+", "foo(1)", "((1)"] { XCTAssertThrowsError(try Calculator.evaluate(bad), bad) }
    }

    func testSearchParsing() {
        let html = #"<a rel="x" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fa.test%2F&amp;rut=1">A <b>one</b></a><a class="result__snippet" href="x">Snip &amp; go</a>"#
        XCTAssertEqual(Web.parseDuckDuckGo(html), [SearchResult(title: "A one", url: "https://a.test/", snippet: "Snip & go")])
        XCTAssertEqual(Web.plainText("<head><title>t</title></head><script>x()</script><p>Hi</p><p>there</p>"), "Hi\nthere")
    }

    func testPrivateAddressesBlocked() {
        for url in ["http://localhost:4141", "http://127.0.0.1", "http://192.168.1.1", "http://10.0.0.2", "http://[::1]/",
                    "http://169.254.169.254/", "file:///etc/passwd", "http://[::ffff:127.0.0.1]/"] {
            XCTAssertFalse(Web.isPublic(URL(string: url)!), url)
        }
        XCTAssertTrue(Web.isPublic(URL(string: "https://93.184.216.34/")!))
    }

    func testToolCallsAndOldChats() throws {
        let chunk = #"{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"c1","function":{"name":"calculator","arguments":"{}"}}]}}]}"#
        XCTAssertEqual(try APIClient.events(from: Data(chunk.utf8)), [.toolCall(index: 0, id: "c1", name: "calculator", arguments: "{}")])
        // A chat saved by version 1 has none of the newer keys.
        let old = #"{"id":"22222222-2222-2222-2222-222222222222","title":"t","systemPrompt":"","pinned":false,"updated":0,"messages":[{"id":"00000000-0000-0000-0000-000000000001","role":"user","content":"hi","reasoning":"","attachments":[],"date":0}]}"#
        XCTAssertEqual(try JSONDecoder().decode(Conversation.self, from: Data(old.utf8)).messages.count, 1)
    }

    func testLiveSearch() async throws {
        guard ProcessInfo.processInfo.environment["CHATDOCK_TEST_WEB"] != nil else { throw XCTSkip("web tests off") }
        let results = try await Web.search("swift programming language", config: SearchConfig())
        XCTAssertFalse(results.isEmpty)
        let page = try await Web.fetch("https://example.com")
        XCTAssertTrue(page.contains("documentation examples"), page)
    }

    func testWorkspaceStaysInside() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let ws = try Workspace(path: dir.path)

        _ = try ws.write("src/a.txt", content: "one\ntwo\ntwo")
        XCTAssertTrue(try ws.read("src/a.txt", offset: 2, limit: 1).hasPrefix("2\ttwo"))
        XCTAssertThrowsError(try ws.edit("src/a.txt", old: "two", new: "x", all: false))
        _ = try ws.edit("src/a.txt", old: "one", new: "uno", all: false)
        XCTAssertTrue(try ws.search("uno", path: "").contains("src/a.txt:1"))

        try FileManager.default.createSymbolicLink(atPath: dir.appendingPathComponent("out").path, withDestinationPath: "/etc")
        try FileManager.default.createSymbolicLink(atPath: dir.appendingPathComponent("dangling").path, withDestinationPath: "/tmp/kambu-none")
        for bad in ["../x", "/etc/hosts", "out/hosts", "dangling", "src/../../x"] {
            XCTAssertThrowsError(try ws.resolve(bad), bad)
        }
        XCTAssertTrue(ws.isSensitive(".git/hooks/pre-commit"))
        XCTAssertThrowsError(try Workspace(path: NSHomeDirectory()))

        let ok = try await ws.run("echo hi > made.txt && cat made.txt", sandboxed: true, timeout: 20)
        XCTAssertTrue(ok.contains("exit 0") && ok.contains("hi"), ok)
        let outside = NSHomeDirectory() + "/kambu-sandbox-probe"
        let denied = try await ws.run("touch \(outside)", sandboxed: true, timeout: 20)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside), denied)
        let slow = try await ws.run("sleep 30", sandboxed: false, timeout: 1)
        XCTAssertTrue(slow.contains("timed out"), slow)
    }

    func testTextToolCalls() {
        let r = AgentRun.textToolCalls("Ok.\n<tool_call>{\"name\":\"read_file\",\"arguments\":{\"path\":\"a\"}}</tool_call>", known: ["read_file"])
        XCTAssertEqual(r.text, "Ok.")
        XCTAssertEqual(r.calls.first?.name, "read_file")
        XCTAssertTrue(AgentRun.textToolCalls("<tool_call>{\"name\":\"rm\"}</tool_call>", known: []).calls.isEmpty)
    }

    /// Full agent turn against a scripted server. Set KAMBU_MOCK_URL.
    @MainActor
    func testAgentLoop() async throws {
        guard let url = ProcessInfo.processInfo.environment["KAMBU_MOCK_URL"] else { throw XCTSkip("no mock server") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        for (model, decision) in [("native", Approval.once), ("notools", .once), ("native", .deny)] {
            let agent = AgentRun(client: try APIClient(baseURL: url, apiKey: ""), model: model,
                                 conversation: Conversation(), history: [Message(role: .user, content: "make hello.txt")])
            agent.workspace = try Workspace(path: dir.path)
            var asked: [String] = []
            agent.approve = { asked.append($0.tool); return decision }
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("hello.txt"))
            let result = await agent.run()
            XCTAssertNil(result.error, model)
            XCTAssertEqual(asked, ["write_file"], model)
            XCTAssertEqual(FileManager.default.fileExists(atPath: dir.appendingPathComponent("hello.txt").path), decision == .once, model)
            XCTAssertTrue(result.content.contains("Finished"), result.content)
        }

        let server = try MCPServer(name: "fake", config: .init(command: "python3", args: [ProcessInfo.processInfo.environment["KAMBU_MOCK_MCP"]!]))
        let tools = try await server.start(directory: nil)
        XCTAssertEqual(tools.map(\.qualified), ["fake__echo"])
        let echoed = try await server.call("echo", arguments: #"{"text":"ping"}"#)
        XCTAssertEqual(echoed, "ping")
        await server.stop()
    }

    /// A real model fixes a real bug. Set KAMBU_AGENT_URL to a server with a tool-capable model.
    @MainActor
    func testLiveAgent() async throws {
        guard let url = ProcessInfo.processInfo.environment["KAMBU_AGENT_URL"] else { throw XCTSkip("no model server") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try "def add(a, b):\n    return a - b\n".write(to: dir.appendingPathComponent("calc.py"), atomically: true, encoding: .utf8)

        let client = try APIClient(baseURL: url, apiKey: "")
        let model = try await client.models()[0]
        var chat = Conversation()
        chat.contextLimit = await client.contextSize()
        let agent = AgentRun(client: client, model: model, conversation: chat, history: [
            Message(role: .user, content: "add() in this folder gives wrong results. Find the bug, fix it, and run python3 to prove add(2,3) is 5.")
        ])
        agent.workspace = try Workspace(path: dir.path)
        agent.autoApprove = true
        agent.maxRounds = 12
        let result = await agent.run()
        for run in result.runs { print("TOOL", run.name, run.input.prefix(150), "->", run.output.prefix(100)) }
        print("ANSWER", result.content.suffix(500), "ERROR", result.error ?? "none", "CONTEXT", chat.contextLimit ?? 0)
        XCTAssertTrue(try String(contentsOf: dir.appendingPathComponent("calc.py"), encoding: .utf8).contains("a + b"))
    }

    /// Runs only when CHATDOCK_TEST_URL is set.
    func testLiveServer() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let url = env["CHATDOCK_TEST_URL"] else { throw XCTSkip("no live server configured") }
        let client = try APIClient(baseURL: url, apiKey: env["CHATDOCK_TEST_KEY"] ?? "")
        let models = try await client.models()
        XCTAssertTrue(models.contains("big-pickle"))
        let file = Attachment(name: "code.txt", kind: .text, text: "The secret word is pineapple.")
        var reply = ""
        for try await event in client.chat(model: "big-pickle", conversation: Conversation(), history: [
            Message(role: .user, content: "What is the secret word in the file? One word.", attachments: [file])
        ]) {
            if case .content(let s) = event { reply += s }
        }
        XCTAssertTrue(reply.lowercased().contains("pineapple"), reply)
    }
}
