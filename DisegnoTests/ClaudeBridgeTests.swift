import Darwin
import Foundation
import SwiftData
import Testing
@testable import Disegno

/// The bridge end to end: a real Unix socket in a temporary folder and a plain POSIX client.
@MainActor
struct ClaudeBridgeTests {
    final class Client: @unchecked Sendable {
        let fd: Int32
        init?(path: String) {
            fd = socket(AF_UNIX, SOCK_STREAM, 0)
            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            _ = withUnsafeMutablePointer(to: &address.sun_path) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: 104) { strncpy($0, path, 103) }
            }
            let result = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            if result != 0 { close(fd); return nil }
            var timeout = timeval(tv_sec: 5, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        }
        deinit { close(fd) }

        func send(_ text: String) {
            let bytes = Array((text + "\n").utf8)
            var sent = 0
            while sent < bytes.count {
                let n = write(fd, Array(bytes[sent...]), bytes.count - sent)
                if n <= 0 { return }
                sent += n
            }
        }

        /// One reply line, or `nil` if the server closed the connection.
        func readLine() -> Data? {
            var data = Data()
            var byte: UInt8 = 0
            while read(fd, &byte, 1) == 1 {
                if byte == 10 { break }
                data.append(byte)
            }
            return data.isEmpty ? nil : data
        }
    }

    private func folder() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dsg\(Int.random(in: 0..<999_999))")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func make(rateLimit: Int = 1000, maxBytes: Int = 10 * 1024 * 1024) throws -> (ClaudeBridge, URL, DiagramStore) {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let tools = ClaudeTools(store: store, sessions: OpenSessions(), presets: []) { _ in }
        let dir = try folder()
        let bridge = ClaudeBridge(folder: dir, tools: tools, callsPerWindow: rateLimit, maxMessageBytes: maxBytes)
        return (bridge, dir, store)
    }

    private func request(_ token: String, _ tool: String, _ arguments: [String: Any] = [:], id: Int = 1) -> String {
        let object: [String: Any] = ["token": token, "id": id, "tool": tool, "arguments": arguments]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: object)) ?? Data(), as: UTF8.self)
    }

    /// The test thread must stay free for the main actor while it waits, so replies are read off it.
    private func ask(_ client: Client, _ text: String) async -> [String: Any]? {
        client.send(text)
        guard let data = await Task.detached(operation: { client.readLine() }).value else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    @Test func startingWritesAPrivateTokenAndSocket() throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        defer { bridge.stop() }
        func mode(_ name: String) -> Int {
            ((try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent(name).path)[.posixPermissions]) as? Int) ?? -1
        }
        #expect(mode(ClaudeBridge.tokenName) == 0o600)
        #expect(mode(ClaudeBridge.socketName) == 0o600)
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        #expect(token.count >= 32)
        #expect(bridge.isRunning)
    }

    @Test func eachStartMakesANewToken() throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        let first = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        bridge.stop()
        try bridge.start()
        defer { bridge.stop() }
        let second = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        #expect(first != second)
    }

    @Test func stoppingRemovesTheSocketAndTheToken() throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        bridge.stop()
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(ClaudeBridge.tokenName).path))
        #expect(!bridge.isRunning)
    }

    @Test func aCallWithTheTokenRunsTheTool() async throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        defer { bridge.stop() }
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        let created = await ask(client, request(token, "create_diagram", ["title": "Hi", "xml": ClaudeToolsTests.twoShapes], id: 7))
        #expect(created?["ok"] as? Bool == true && created?["id"] as? Int == 7)
        let listed = await ask(client, request(token, "list_diagrams"))
        #expect((listed?["text"] as? String)?.contains("Hi") == true)
        #expect(bridge.isClientConnected)
    }

    @Test func aPictureComesBackAsBase64() async throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        defer { bridge.stop() }
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        let created = await ask(client, request(token, "create_diagram", ["title": "Hi", "xml": ClaudeToolsTests.twoShapes]))
        let id = try #require((try JSONSerialization.jsonObject(with: Data((created?["text"] as? String ?? "").utf8)) as? [String: Any])?["id"] as? String)
        let exported = await ask(client, request(token, "export_png", ["id": id]))
        let png = try #require(Data(base64Encoded: exported?["png"] as? String ?? ""))
        #expect(Array(png.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
    }

    @Test func aWrongOrMissingTokenIsRefusedAndNothingRuns() async throws {
        let (bridge, dir, store) = try make()
        try bridge.start()
        defer { bridge.stop() }
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        let wrong = await ask(client, request("wrong", "create_diagram", ["title": "X", "xml": ClaudeToolsTests.twoShapes]))
        #expect(wrong?["ok"] as? Bool == false)
        let missing = await ask(client, #"{"id":2,"tool":"create_diagram","arguments":{"title":"X","xml":"<a/>"}}"#)
        #expect(missing?["ok"] as? Bool == false)
        #expect(try store.context.fetchCount(FetchDescriptor<Diagram>()) == 0)
    }

    @Test func garbageGetsAnErrorNotACrash() async throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        defer { bridge.stop() }
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        #expect(await ask(client, "this is not json")?["ok"] as? Bool == false)
        #expect(await ask(client, "[1,2,3]")?["ok"] as? Bool == false)
        let unknown = await ask(client, request(token, "delete_diagram"))
        #expect(unknown?["ok"] as? Bool == false)
        let stillWorks = await ask(client, request(token, "list_diagrams"))
        #expect(stillWorks?["ok"] as? Bool == true)
    }

    @Test func anOversizedMessageIsRefusedAndTheConnectionClosed() async throws {
        let (bridge, dir, _) = try make(maxBytes: 2_000)
        try bridge.start()
        defer { bridge.stop() }
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        let big = request(token, "create_diagram", ["title": "Big", "xml": String(repeating: "a", count: 5_000)])
        let reply = await ask(client, big)
        #expect(reply?["ok"] as? Bool == false)
        #expect(await Task.detached { client.readLine() }.value == nil)   // closed
    }

    @Test func tooManyCallsAreSlowedDown() async throws {
        let (bridge, dir, _) = try make(rateLimit: 3)
        try bridge.start()
        defer { bridge.stop() }
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        var results: [Bool] = []
        for i in 0..<5 { results.append(await ask(client, request(token, "list_diagrams", id: i))?["ok"] as? Bool ?? false) }
        #expect(results == [true, true, true, false, false])
    }

    @Test func disconnectingClosesTheClient() async throws {
        let (bridge, dir, _) = try make()
        try bridge.start()
        defer { bridge.stop() }
        let token = try String(contentsOf: dir.appendingPathComponent(ClaudeBridge.tokenName), encoding: .utf8)
        let client = try #require(Client(path: dir.appendingPathComponent(ClaudeBridge.socketName).path))
        _ = await ask(client, request(token, "list_diagrams"))
        bridge.disconnectClients()
        #expect(await Task.detached { client.readLine() }.value == nil)
    }

    @Test func aSocketPathThatIsTooLongIsRefusedClearly() throws {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let tools = ClaudeTools(store: DiagramStore(context: ModelContext(container)), sessions: OpenSessions(), presets: []) { _ in }
        let long = URL(fileURLWithPath: "/tmp/" + String(repeating: "x", count: 120))
        #expect(throws: ClaudeBridgeError.self) { try ClaudeBridge(folder: long, tools: tools).start() }
    }
}

@MainActor
struct ClaudeBridgeLeftoverTests {
    @Test func leftoversFromACrashedRunAreCleared() throws {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let tools = ClaudeTools(store: DiagramStore(context: ModelContext(container)), sessions: OpenSessions(), presets: []) { _ in }
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dsg-left-\(Int.random(in: 0..<999_999))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bridge = ClaudeBridge(folder: dir, tools: tools)
        try "old".write(to: bridge.tokenURL, atomically: true, encoding: .utf8)
        try "old".write(to: bridge.socketURL, atomically: true, encoding: .utf8)
        bridge.removeLeftovers()
        #expect(!FileManager.default.fileExists(atPath: bridge.tokenURL.path) && !FileManager.default.fileExists(atPath: bridge.socketURL.path))
    }
}
