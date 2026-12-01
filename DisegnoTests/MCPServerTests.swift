import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct MCPServerTests {
    private func server(_ forward: @escaping (String, [String: Any]) -> ForwardResult = { _, _ in .failure("unused") }) -> MCPServer {
        MCPServer(forward: forward)
    }

    private func send(_ server: MCPServer, _ object: [String: Any]) throws -> [String: Any]? {
        let line = try JSONSerialization.data(withJSONObject: object)
        guard let reply = server.handle(line: line) else { return nil }
        return try #require(try JSONSerialization.jsonObject(with: reply) as? [String: Any])
    }

    @Test func initializeAnswersWithToolsCapability() throws {
        let reply = try #require(try send(server(), ["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "2025-06-18", "capabilities": [:], "clientInfo": ["name": "x", "version": "1"]]]))
        let result = try #require(reply["result"] as? [String: Any])
        #expect(result["protocolVersion"] as? String == "2025-06-18")
        #expect((result["capabilities"] as? [String: Any])?["tools"] != nil)
        #expect((result["serverInfo"] as? [String: Any])?["name"] as? String == "disegno")
        #expect(reply["id"] as? Int == 1)
    }

    @Test func notificationsGetNoReply() throws {
        #expect(try send(server(), ["jsonrpc": "2.0", "method": "notifications/initialized"]) == nil)
    }

    @Test func toolsListMatchesTheAppsTools() throws {
        let reply = try #require(try send(server(), ["jsonrpc": "2.0", "id": 2, "method": "tools/list"]))
        let tools = try #require((reply["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        #expect(Set(tools.compactMap { $0["name"] as? String }) == Set(ClaudeTools.toolNames))
        for tool in tools {
            #expect((tool["description"] as? String)?.isEmpty == false)
            #expect((tool["inputSchema"] as? [String: Any])?["type"] as? String == "object")
        }
    }

    @Test func aToolCallIsForwardedAndTheTextComesBack() throws {
        var seen: (String, [String: Any])?
        let mcp = server { tool, args in seen = (tool, args); return .success(text: #"{"ok":1}"#, png: nil) }
        let reply = try #require(try send(mcp, ["jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": ["name": "list_diagrams", "arguments": ["a": 1]]]))
        #expect(seen?.0 == "list_diagrams" && seen?.1["a"] as? Int == 1)
        let result = try #require(reply["result"] as? [String: Any])
        let content = try #require(result["content"] as? [[String: Any]])
        #expect(content.first?["type"] as? String == "text" && content.first?["text"] as? String == #"{"ok":1}"#)
        #expect(result["isError"] as? Bool != true)
    }

    @Test func aPictureBecomesAnImageContent() throws {
        let mcp = server { _, _ in .success(text: "{}", png: Data([1, 2, 3])) }
        let reply = try #require(try send(mcp, ["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "export_png", "arguments": [:]]]))
        let content = try #require((reply["result"] as? [String: Any])?["content"] as? [[String: Any]])
        let image = try #require(content.first { $0["type"] as? String == "image" })
        #expect(image["mimeType"] as? String == "image/png" && image["data"] as? String == Data([1, 2, 3]).base64EncodedString())
    }

    @Test func aFailureIsAToolErrorNotAProtocolError() throws {
        let mcp = server { _, _ in .failure("No such diagram.") }
        let reply = try #require(try send(mcp, ["jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": ["name": "get_diagram", "arguments": [:]]]))
        let result = try #require(reply["result"] as? [String: Any])
        #expect(result["isError"] as? Bool == true)
        #expect(((result["content"] as? [[String: Any]])?.first?["text"] as? String) == "No such diagram.")
        #expect(reply["error"] == nil)
    }

    @Test func unknownToolsAndMethodsAreRefusedWithoutForwarding() throws {
        var forwarded = false
        let mcp = server { _, _ in forwarded = true; return .success(text: "", png: nil) }
        let tool = try #require(try send(mcp, ["jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": ["name": "delete_diagram", "arguments": [:]]]))
        #expect((tool["result"] as? [String: Any])?["isError"] as? Bool == true)
        let method = try #require(try send(mcp, ["jsonrpc": "2.0", "id": 7, "method": "resources/list"]))
        #expect((method["error"] as? [String: Any])?["code"] as? Int == -32601)
        #expect(!forwarded)
    }

    @Test func garbageGetsAParseError() throws {
        let reply = try #require(server().handle(line: Data("nope".utf8)))
        let object = try #require(try JSONSerialization.jsonObject(with: reply) as? [String: Any])
        #expect((object["error"] as? [String: Any])?["code"] as? Int == -32700)
    }

    @Test func pingAnswersEmpty() throws {
        let reply = try #require(try send(server(), ["jsonrpc": "2.0", "id": 8, "method": "ping"]))
        #expect(reply["result"] as? [String: Any] != nil)
    }

    // MARK: Through a real socket to the app side

    @Test func aClaudeClientCanMakeAndLookAtADiagram() async throws {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let tools = ClaudeTools(store: store, sessions: OpenSessions(), presets: []) { _ in }
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dsg\(Int.random(in: 0..<999_999))")
        let bridge = ClaudeBridge(folder: dir, tools: tools)
        try bridge.start()
        defer { bridge.stop() }

        let mcp = MCPServer { tool, args in BridgeClient(folder: dir).call(tool, args) }
        func call(_ id: Int, _ tool: String, _ args: [String: Any]) async throws -> [String: Any] {
            let line = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, "method": "tools/call", "params": ["name": tool, "arguments": args]])
            // The client blocks on the socket, so it runs off the main actor, which the bridge needs.
            let reply = await Task.detached { mcp.handle(line: line) }.value
            let data = try #require(reply)
            return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let created = try await call(1, "create_diagram", ["title": "Via MCP", "xml": ClaudeToolsTests.twoShapes])
        let text = try #require(((created["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String)
        let id = try #require((try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])?["id"] as? String)
        let picture = try await call(2, "export_png", ["id": id])
        let content = try #require((picture["result"] as? [String: Any])?["content"] as? [[String: Any]])
        #expect(content.contains { $0["type"] as? String == "image" })
        let refused = try await call(3, "get_diagram", ["id": UUID().uuidString])
        #expect((refused["result"] as? [String: Any])?["isError"] as? Bool == true)
    }

    @Test func withoutTheAppRunningTheErrorSaysSo() {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dsg-none-\(Int.random(in: 0..<999_999))")
        guard case .failure(let message) = BridgeClient(folder: dir).call("list_diagrams", [:]) else {
            Issue.record("expected a failure")
            return
        }
        #expect(message.contains("Allow Claude to connect"))
    }
}
