import Darwin
import Foundation

/// How the helper talks to the app: one connection per tool call to the Unix socket, with the token from
/// the file next to it. Compiled into both the app (for tests) and the helper.
struct BridgeClient {
    /// The app's container folder, where the socket and the token live.
    let folder: URL

    static let socketName = "c.sock"
    static let tokenName = "claude.token"
    static let maxReplyBytes = 40 * 1024 * 1024

    private static let notRunning = "Disegno is not reachable. Open Disegno and turn on “Allow Claude to connect” in Settings."

    func call(_ tool: String, _ arguments: [String: Any]) -> ForwardResult {
        guard let token = try? String(contentsOf: folder.appendingPathComponent(Self.tokenName), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty else { return .failure(Self.notRunning) }
        let path = folder.appendingPathComponent(Self.socketName).path
        guard path.utf8.count <= 103, let fd = connect(to: path) else { return .failure(Self.notRunning) }
        defer { close(fd) }

        let request: [String: Any] = ["token": token, "id": 1, "tool": tool, "arguments": arguments]
        guard var line = try? JSONSerialization.data(withJSONObject: request) else { return .failure("The request could not be written.") }
        line.append(10)
        guard writeAll(line, to: fd) else { return .failure("The connection to Disegno was lost.") }

        var reply = Data()
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while !reply.contains(10) {
            let count = read(fd, &chunk, chunk.count)
            if count <= 0 { break }
            reply.append(contentsOf: chunk[0..<count])
            if reply.count > Self.maxReplyBytes { return .failure("The answer from Disegno was too large.") }
        }
        guard let object = (try? JSONSerialization.jsonObject(with: reply.prefix { $0 != 10 })) as? [String: Any] else {
            return .failure("Disegno closed the connection without an answer.")
        }
        if object["ok"] as? Bool == true {
            return .success(text: object["text"] as? String ?? "", png: (object["png"] as? String).flatMap { Data(base64Encoded: $0) })
        }
        return .failure(object["error"] as? String ?? "Disegno could not do that.")
    }

    private func connect(to path: String) -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        _ = withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 104) { strncpy($0, path, 103) }
        }
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if result != 0 { close(fd); return nil }
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    private func writeAll(_ data: Data, to fd: Int32) -> Bool {
        let bytes = [UInt8](data)
        var sent = 0
        while sent < bytes.count {
            let count = bytes[sent...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            if count <= 0 { return false }
            sent += count
        }
        return true
    }
}
