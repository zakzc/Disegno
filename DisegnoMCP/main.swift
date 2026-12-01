import Foundation

// disegno-mcp: an MCP server on stdio that lets Claude use the running Disegno app.
// It is built from this file plus Disegno/ClaudeBridge/MCPServer.swift and BridgeClient.swift
// (see scripts/release.sh). It reads one JSON-RPC message per line and answers on stdout;
// anything for people goes to stderr.

let folder: URL = {
    if let override = ProcessInfo.processInfo.environment["DISEGNO_DIR"], !override.isEmpty {
        return URL(fileURLWithPath: override)
    }
    return FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Containers/com.zakzangrando.Disegno/Data")
}()

let client = BridgeClient(folder: folder)
let server = MCPServer { tool, arguments in client.call(tool, arguments) }

FileHandle.standardError.write(Data("disegno-mcp: ready (app folder: \(folder.path))\n".utf8))
while let line = readLine(strippingNewline: true) {
    guard !line.isEmpty, let reply = server.handle(line: Data(line.utf8)) else { continue }
    FileHandle.standardOutput.write(reply + Data([10]))
}
