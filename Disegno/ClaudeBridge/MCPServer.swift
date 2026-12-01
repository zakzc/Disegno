import Foundation

/// What the app answered for one tool call.
enum ForwardResult {
    case success(text: String, png: Data?)
    case failure(String)
}

/// The MCP side of `disegno-mcp`: JSON-RPC 2.0 over stdio (one message per line). It answers `initialize`,
/// `tools/list` and `tools/call`, and passes each tool call on to the app. This file is compiled into both
/// the app (so it is tested) and the helper.
struct MCPServer: @unchecked Sendable {
    static let protocolVersion = "2025-06-18"

    /// Sends a tool call to the app and waits for the answer.
    let forward: (String, [String: Any]) -> ForwardResult

    /// The reply line for one incoming line; `nil` for notifications, which get no reply.
    func handle(line: Data) -> Data? {
        guard let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else {
            return encode(error: -32700, "Parse error", id: nil)
        }
        let id = message["id"]
        guard let method = message["method"] as? String else { return id == nil ? nil : encode(error: -32600, "Invalid request", id: id) }
        if id == nil { return nil }   // a notification such as notifications/initialized
        let params = message["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String
            return encode(result: [
                "protocolVersion": asked ?? Self.protocolVersion,
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": "disegno", "version": "1.0"],
            ], id: id)
        case "ping":
            return encode(result: [:], id: id)
        case "tools/list":
            return encode(result: ["tools": MCPTools.all], id: id)
        case "tools/call":
            return encode(result: call(params), id: id)
        default:
            return encode(error: -32601, "Method not found", id: id)
        }
    }

    private func call(_ params: [String: Any]) -> [String: Any] {
        guard let name = params["name"] as? String, MCPTools.names.contains(name) else {
            return failure("Unknown tool “\(params["name"] as? String ?? "")”.")
        }
        switch forward(name, params["arguments"] as? [String: Any] ?? [:]) {
        case .failure(let message):
            return failure(message)
        case .success(let text, let png):
            var content: [[String: Any]] = [["type": "text", "text": text]]
            if let png { content.append(["type": "image", "data": png.base64EncodedString(), "mimeType": "image/png"]) }
            return ["content": content]
        }
    }

    private func failure(_ message: String) -> [String: Any] {
        ["content": [["type": "text", "text": message]], "isError": true]
    }

    private func encode(result: [String: Any], id: Any?) -> Data? {
        var object: [String: Any] = ["jsonrpc": "2.0", "result": result]
        if let id { object["id"] = id }
        return try? JSONSerialization.data(withJSONObject: object)
    }

    private func encode(error code: Int, _ message: String, id: Any?) -> Data? {
        let object: [String: Any] = ["jsonrpc": "2.0", "id": id ?? NSNull(), "error": ["code": code, "message": message]]
        return try? JSONSerialization.data(withJSONObject: object)
    }
}

/// The tool descriptions Claude reads.
enum MCPTools {
    static var names: Set<String> { Set(all.compactMap { $0["name"] as? String }) }

    private static func schema(_ properties: [String: Any], required: [String] = []) -> [String: Any] {
        ["type": "object", "properties": properties, "required": required]
    }

    private nonisolated(unsafe) static let id: [String: Any] = ["type": "string", "description": "The diagram id from create_diagram or list_diagrams."]

    nonisolated(unsafe) static let all: [[String: Any]] = [
        [
            "name": "create_diagram",
            "description": "Create a new diagram in Disegno from draw.io XML (an <mxfile> with one <diagram> per page, or a bare <mxGraphModel>). Use style strings such as \"rounded=1;whiteSpace=wrap;html=1;fillColor=#dae8fc;\" and edges with source and target ids. Returns the new diagram's id and a summary. At most 2,000 cells.",
            "inputSchema": schema(["title": ["type": "string"], "xml": ["type": "string", "description": "draw.io XML."]], required: ["title", "xml"]),
        ],
        [
            "name": "list_diagrams",
            "description": "List the diagrams Claude created in Disegno (it cannot see any others).",
            "inputSchema": schema([:]),
        ],
        [
            "name": "open_diagram",
            "description": "Show one of Claude's diagrams in the Disegno window.",
            "inputSchema": schema(["id": id], required: ["id"]),
        ],
        [
            "name": "get_diagram",
            "description": "Get a diagram's draw.io XML plus a summary (pages, shape and edge counts, labels).",
            "inputSchema": schema(["id": id], required: ["id"]),
        ],
        [
            "name": "update_diagram",
            "description": "Change a diagram as one undoable step. Give either `operations` (a list) or `xml` (replaces everything on the page). Operations: add_vertex {id?, x, y, width, height, value, style, parent?}; add_edge {id?, source, target, value?, style?}; set_value {id, value}; set_style {id, style}; set_geometry {id, x?, y?, width?, height?}; move {id, dx, dy}; remove {id} (also removes connected edges); insert_preset {preset, x, y}; add_xml {xml, x?, y?} (adds a fragment). If any operation is invalid nothing changes. An open window shows the change live.",
            "inputSchema": schema([
                "id": id,
                "operations": ["type": "array", "items": ["type": "object", "properties": ["op": ["type": "string"]], "required": ["op"]]],
                "xml": ["type": "string", "description": "draw.io XML that replaces the page's contents."],
                "page": ["type": "string", "description": "Page id or name; defaults to the page that is showing."],
            ], required: ["id"]),
        ],
        [
            "name": "list_presets",
            "description": "List the ready-made shapes (post-its, cards, frames…) that insert_preset can place.",
            "inputSchema": schema([:]),
        ],
        [
            "name": "insert_preset",
            "description": "Place a preset on a diagram with its top-left corner at (x, y).",
            "inputSchema": schema(["id": id, "preset": ["type": "string", "description": "A preset id from list_presets."], "x": ["type": "number"], "y": ["type": "number"], "page": ["type": "string"]], required: ["id", "preset"]),
        ],
        [
            "name": "export_png",
            "description": "Render a diagram page to a PNG so you can look at the result and fix it.",
            "inputSchema": schema(["id": id, "page": ["type": "string"], "scale": ["type": "number", "description": "1 to 3; default 1."]], required: ["id"]),
        ],
    ]
}
