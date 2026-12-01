import Darwin
import Foundation

enum ClaudeBridgeError: LocalizedError {
    case pathTooLong(String)
    case system(String, Int32)

    var errorDescription: String? {
        switch self {
        case .pathTooLong(let path): "The socket path is too long for the system (\(path.utf8.count) bytes, the limit is 103)."
        case .system(let what, let code): "\(what) failed: \(String(cString: strerror(code)))."
        }
    }
}

/// A small line-based Unix domain socket server: one thread accepts, one thread per connection reads
/// newline-terminated messages and answers each. It knows nothing about Claude; the handler does the work.
final class UnixSocketServer: @unchecked Sendable {
    /// Called on the connection's thread for each message; returns the reply line.
    typealias Handler = @Sendable (Data) -> Data

    private let path: String
    private let maxMessageBytes: Int
    private let handler: Handler
    private let oversizeReply: Data
    private let onConnectionCount: @Sendable (Int) -> Void

    private let lock = NSLock()
    private var listener: Int32 = -1
    private var running = false
    private var clients: Set<Int32> = []

    init(
        path: String, maxMessageBytes: Int, oversizeReply: Data,
        onConnectionCount: @escaping @Sendable (Int) -> Void, handler: @escaping Handler
    ) {
        self.path = path
        self.maxMessageBytes = maxMessageBytes
        self.oversizeReply = oversizeReply
        self.onConnectionCount = onConnectionCount
        self.handler = handler
    }

    func start() throws {
        guard path.utf8.count <= 103 else { throw ClaudeBridgeError.pathTooLong(path) }
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ClaudeBridgeError.system("Creating the socket", errno) }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        _ = withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 104) { strncpy($0, path, 103) }
        }
        // Only this user may connect: the socket is created owner-only.
        let oldMask = umask(0o177)
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        umask(oldMask)
        guard bound == 0 else {
            let code = errno
            close(fd)
            throw ClaudeBridgeError.system("Binding the socket", code)
        }
        chmod(path, 0o600)
        guard listen(fd, 4) == 0 else {
            let code = errno
            close(fd)
            unlink(path)
            throw ClaudeBridgeError.system("Listening on the socket", code)
        }

        lock.lock()
        listener = fd
        running = true
        lock.unlock()
        Thread.detachNewThread { [self] in acceptLoop(fd) }
    }

    func stop() {
        lock.lock()
        running = false
        let open = clients
        lock.unlock()
        for client in open { shutdown(client, SHUT_RDWR) }
        // The accept loop closes the listener when it sees `running` is false.
        unlink(path)
    }

    /// Closes every connection but keeps listening.
    func disconnectClients() {
        lock.lock()
        let open = clients
        lock.unlock()
        for client in open { shutdown(client, SHUT_RDWR) }
    }

    private var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return running
    }

    private func acceptLoop(_ fd: Int32) {
        while isRunning {
            var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&poller, 1, 200) > 0 else { continue }
            let client = accept(fd, nil, nil)
            guard client >= 0 else { continue }
            var noSigPipe: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            lock.lock()
            clients.insert(client)
            let count = clients.count
            lock.unlock()
            onConnectionCount(count)
            Thread.detachNewThread { [self] in serve(client) }
        }
        close(fd)
    }

    private func serve(_ client: Int32) {
        defer {
            close(client)
            lock.lock()
            clients.remove(client)
            let count = clients.count
            lock.unlock()
            onConnectionCount(count)
        }
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            while let newline = buffer.firstIndex(of: 10) {
                let line = buffer[buffer.startIndex..<newline]
                buffer.removeSubrange(buffer.startIndex...newline)
                guard line.count <= maxMessageBytes else { _ = send(oversizeReply, to: client); return }
                if line.isEmpty { continue }
                guard send(handler(Data(line)), to: client) else { return }
            }
            // A message that is still growing past the limit is cut off before it fills the memory.
            if buffer.count > maxMessageBytes { _ = send(oversizeReply, to: client); return }
            let count = read(client, &chunk, chunk.count)
            if count <= 0 { return }
            buffer.append(contentsOf: chunk[0..<count])
        }
    }

    private func send(_ reply: Data, to client: Int32) -> Bool {
        var bytes = [UInt8](reply)
        bytes.append(10)
        var sent = 0
        while sent < bytes.count {
            let count = bytes[sent...].withUnsafeBytes { write(client, $0.baseAddress, $0.count) }
            if count <= 0 { return false }
            sent += count
        }
        return true
    }
}
