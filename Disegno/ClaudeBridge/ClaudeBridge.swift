import Foundation
import Observation
import Security

/// The app side of the Claude integration (spec 3.9): a Unix socket in the app's container, a fresh token
/// every time it starts, and the rules every call goes through (token, rate limit, size). Off until the
/// user turns it on in Settings.
@MainActor
@Observable
final class ClaudeBridge {
    static let socketName = "c.sock"
    static let tokenName = "claude.token"

    private(set) var isRunning = false
    private(set) var isClientConnected = false
    private(set) var lastError: String?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let tools: ClaudeTools
    @ObservationIgnored private let maxMessageBytes: Int
    @ObservationIgnored private var limiter: RateLimiter
    @ObservationIgnored private var token = ""
    @ObservationIgnored private var server: UnixSocketServer?

    init(folder: URL, tools: ClaudeTools, callsPerWindow: Int = 120, window: TimeInterval = 10, maxMessageBytes: Int = 10 * 1024 * 1024) {
        self.folder = folder
        self.tools = tools
        self.maxMessageBytes = maxMessageBytes
        self.limiter = RateLimiter(limit: callsPerWindow, window: window)
    }

    var socketURL: URL { folder.appendingPathComponent(Self.socketName) }
    var tokenURL: URL { folder.appendingPathComponent(Self.tokenName) }

    // MARK: Switching on and off

    func start() throws {
        guard !isRunning else { return }
        lastError = nil
        do {
            guard socketURL.path.utf8.count <= 103 else { throw ClaudeBridgeError.pathTooLong(socketURL.path) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            token = try Self.makeToken()
            try writePrivately(token, to: tokenURL)
            let box = WeakBridge(self)
            let oversize = Self.reply(id: nil, error: "The message is larger than the limit of \(maxMessageBytes / 1024) KB.")
            let server = UnixSocketServer(
                path: socketURL.path, maxMessageBytes: maxMessageBytes, oversizeReply: oversize,
                onConnectionCount: { count in DispatchQueue.main.async { box.bridge?.isClientConnected = count > 0 } },
                handler: { line in
                    // The tools work on the app's data, which lives on the main thread.
                    DispatchQueue.main.sync { MainActor.assumeIsolated { box.bridge?.respond(to: line) ?? Data() } }
                }
            )
            try server.start()
            self.server = server
            isRunning = true
        } catch {
            try? FileManager.default.removeItem(at: tokenURL)
            lastError = error.localizedDescription
            throw error
        }
    }

    func stop() {
        server?.stop()
        server = nil
        try? FileManager.default.removeItem(at: tokenURL)
        try? FileManager.default.removeItem(at: socketURL)
        token = ""
        isRunning = false
        isClientConnected = false
    }

    /// Deletes a socket and token file that a previous run left behind.
    func removeLeftovers() {
        guard !isRunning else { return }
        try? FileManager.default.removeItem(at: tokenURL)
        try? FileManager.default.removeItem(at: socketURL)
    }

    func disconnectClients() {
        server?.disconnectClients()
    }

    // MARK: One message

    /// Checks the token and the rate, runs the tool, and builds the reply line. Never throws: a problem is an error reply.
    func respond(to line: Data) -> Data {
        guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else {
            return Self.reply(id: nil, error: "The message is not a JSON object.")
        }
        let id = object["id"]
        guard let given = object["token"] as? String, Self.matches(given, token) else {
            return Self.reply(id: id, error: "Not allowed: the token is missing or wrong.")
        }
        guard limiter.allow() else {
            return Self.reply(id: id, error: "Too many calls; wait a few seconds and try again.")
        }
        guard let name = object["tool"] as? String else { return Self.reply(id: id, error: "The message has no “tool”.") }
        do {
            let output = try tools.call(name, object["arguments"] as? [String: Any] ?? [:])
            var result: [String: Any] = ["ok": true, "text": output.text]
            if let id { result["id"] = id }
            if let png = output.png { result["png"] = png.base64EncodedString() }
            return (try? JSONSerialization.data(withJSONObject: result)) ?? Self.reply(id: id, error: "The reply could not be written.")
        } catch {
            return Self.reply(id: id, error: error.localizedDescription)
        }
    }

    nonisolated static func reply(id: Any?, error: String) -> Data {
        var result: [String: Any] = ["ok": false, "error": error]
        if let id { result["id"] = id }
        return (try? JSONSerialization.data(withJSONObject: result)) ?? Data()
    }

    // MARK: Token

    private final class WeakBridge: @unchecked Sendable {
        weak var bridge: ClaudeBridge?
        init(_ bridge: ClaudeBridge) { self.bridge = bridge }
    }

    private static func makeToken() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw ClaudeBridgeError.system("Making a token", EIO)
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Compares without stopping at the first difference.
    private nonisolated static func matches(_ given: String, _ expected: String) -> Bool {
        let a = Array(given.utf8), b = Array(expected.utf8)
        guard !b.isEmpty, a.count == b.count else { return false }
        return zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private func writePrivately(_ text: String, to url: URL) throws {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        guard fd >= 0 else { throw ClaudeBridgeError.system("Writing the token", errno) }
        defer { close(fd) }
        fchmod(fd, 0o600)
        let bytes = Array(text.utf8)
        guard write(fd, bytes, bytes.count) == bytes.count else { throw ClaudeBridgeError.system("Writing the token", errno) }
    }
}

/// At most `limit` calls in any `window` seconds.
struct RateLimiter {
    let limit: Int
    let window: TimeInterval
    private var times: [Date] = []

    init(limit: Int, window: TimeInterval) {
        self.limit = limit
        self.window = window
    }

    mutating func allow(now: Date = .now) -> Bool {
        times.removeAll { now.timeIntervalSince($0) >= window }
        guard times.count < limit else { return false }
        times.append(now)
        return true
    }
}
