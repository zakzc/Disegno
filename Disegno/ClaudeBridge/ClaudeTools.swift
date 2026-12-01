import CoreGraphics
import Foundation
import SwiftData

enum ClaudeError: LocalizedError, Equatable {
    case unknownTool(String)
    case badArguments(String)
    /// The diagram does not exist, or Claude did not create it (the two look the same on purpose).
    case notFound
    case tooLarge(String)
    case invalidDiagram(String)

    var errorDescription: String? {
        switch self {
        case .unknownTool(let name): "There is no tool called “\(name)”."
        case .badArguments(let reason): reason
        case .notFound: "No such diagram. Claude can only use diagrams it created in Disegno."
        case .tooLarge(let reason): reason
        case .invalidDiagram(let reason): "The diagram could not be read: \(reason)"
        }
    }
}

/// What a tool hands back: text (JSON), and for `export_png` the picture.
struct ToolOutput {
    var text: String
    var png: Data?
}

/// The tools Claude can use (spec 3.9). Each call is checked first, applied as one undoable edit, and
/// only touches diagrams Claude created. No tool deletes a diagram.
@MainActor
final class ClaudeTools {
    static let maxCellsPerCall = 2_000
    static let toolNames = [
        "create_diagram", "list_diagrams", "open_diagram", "get_diagram", "update_diagram",
        "list_presets", "insert_preset", "export_png",
    ]

    private let store: DiagramStore
    private let sessions: OpenSessions
    private let presets: [Preset]
    private let onOpen: (Diagram) -> Void

    init(store: DiagramStore, sessions: OpenSessions = .shared, presets: [Preset], onOpen: @escaping (Diagram) -> Void) {
        self.store = store
        self.sessions = sessions
        self.presets = presets
        self.onOpen = onOpen
    }

    func call(_ tool: String, _ arguments: [String: Any]) throws -> ToolOutput {
        switch tool {
        case "create_diagram": try createDiagram(arguments)
        case "list_diagrams": try listDiagrams()
        case "open_diagram": try openDiagram(arguments)
        case "get_diagram": try getDiagram(arguments)
        case "update_diagram": try updateDiagram(arguments)
        case "list_presets": try listPresets()
        case "insert_preset": try insertPreset(arguments)
        case "export_png": try exportPNG(arguments)
        default: throw ClaudeError.unknownTool(tool)
        }
    }

    // MARK: Helpers

    private func json(_ object: [String: Any]) throws -> ToolOutput {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return ToolOutput(text: String(decoding: data, as: UTF8.self))
    }

    private func string(_ arguments: [String: Any], _ key: String) throws -> String {
        guard let value = arguments[key] as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ClaudeError.badArguments("“\(key)” is required.")
        }
        return value
    }

    private func number(_ dictionary: [String: Any], _ key: String) -> Double? {
        (dictionary[key] as? NSNumber)?.doubleValue
    }

    /// The diagram with this id, if Claude made it and it is not in the trash.
    private func claudeDiagram(_ arguments: [String: Any]) throws -> Diagram {
        guard let text = arguments["id"] as? String, let id = UUID(uuidString: text) else { throw ClaudeError.notFound }
        let all = (try? store.context.fetch(FetchDescriptor<Diagram>())) ?? []
        guard let diagram = all.first(where: { $0.id == id && $0.createdByClaude && !$0.isInTrash }) else { throw ClaudeError.notFound }
        return diagram
    }

    private func read(_ xml: String) throws -> DiagramFile {
        guard xml.utf8.count <= 10 * 1024 * 1024 else { throw ClaudeError.tooLarge("The diagram is larger than 10 MB.") }
        let file: DiagramFile
        do {
            file = try DrawioReader.read(Data(xml.utf8)).file
        } catch {
            throw ClaudeError.invalidDiagram(String(describing: error))
        }
        let count = file.pages.reduce(0) { $0 + $1.model.cells.count }
        guard count <= Self.maxCellsPerCall else {
            throw ClaudeError.tooLarge("A call can carry at most \(Self.maxCellsPerCall) cells; this one has \(count).")
        }
        return file
    }

    private func summary(of file: DiagramFile) -> [[String: Any]] {
        file.pages.map { page in
            let model = page.model
            let order = model.drawOrder()
            return [
                "id": page.id, "name": page.name,
                "shapes": order.filter { model.cells[$0]?.kind == .vertex }.count,
                "edges": order.filter { model.cells[$0]?.kind == .edge }.count,
                "labels": order.compactMap { id in model.cells[id].map(model.plainLabel(of:)) }.filter { !$0.isEmpty },
            ]
        }
    }

    private func currentFile(of diagram: Diagram) throws -> DiagramFile {
        if let session = sessions.session(for: diagram.id) { return session.file }
        return try read(diagram.xml)
    }

    // MARK: Tools

    private func createDiagram(_ arguments: [String: Any]) throws -> ToolOutput {
        let title = try string(arguments, "title").trimmingCharacters(in: .whitespacesAndNewlines)
        let file = try read(try string(arguments, "xml"))
        let diagram = try store.create(title: title, file: file, background: AppSettings.load().defaultPalette ?? .systemDefault)
        diagram.createdByClaude = true
        try store.context.save()
        return try json(["id": diagram.id.uuidString, "title": diagram.title, "pages": summary(of: file)])
    }

    private func listDiagrams() throws -> ToolOutput {
        let all = (try? store.context.fetch(FetchDescriptor<Diagram>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)]))) ?? []
        let items = all.filter { $0.createdByClaude && !$0.isInTrash }.map { diagram -> [String: Any] in
            ["id": diagram.id.uuidString, "title": diagram.title, "modified": ISO8601DateFormatter().string(from: diagram.modifiedAt)]
        }
        return try json(["diagrams": items])
    }

    private func openDiagram(_ arguments: [String: Any]) throws -> ToolOutput {
        let diagram = try claudeDiagram(arguments)
        onOpen(diagram)
        return try json(["opened": diagram.id.uuidString])
    }

    private func getDiagram(_ arguments: [String: Any]) throws -> ToolOutput {
        let diagram = try claudeDiagram(arguments)
        let file = try currentFile(of: diagram)
        let xml = String(decoding: try DrawioWriter.write(file, compressed: false), as: UTF8.self)
        return try json(["id": diagram.id.uuidString, "title": diagram.title, "pages": summary(of: file), "xml": xml])
    }

    private func listPresets() throws -> ToolOutput {
        try json(["presets": presets.map { ["id": $0.id, "title": $0.title] }])
    }

    private func exportPNG(_ arguments: [String: Any]) throws -> ToolOutput {
        let diagram = try claudeDiagram(arguments)
        let file = try currentFile(of: diagram)
        let page = (arguments["page"] as? String).flatMap { name in file.pages.first { $0.id == name || $0.name == name } } ?? file.pages[0]
        var options = ExportOptions(format: .png)
        options.scale = min(max(CGFloat(number(arguments, "scale") ?? 1), 1), 3)
        options.border = 16
        let png: Data
        do {
            png = try ExportService.export(file, pageID: page.id, selection: [], palette: diagram.canvasBackground, options: options)
        } catch {
            throw ClaudeError.badArguments("The page is empty, so there is nothing to draw.")
        }
        var output = try json(["id": diagram.id.uuidString, "page": page.name, "bytes": png.count])
        output.png = png
        return output
    }

    // MARK: Editing

    private func updateDiagram(_ arguments: [String: Any]) throws -> ToolOutput {
        let diagram = try claudeDiagram(arguments)
        let xml = arguments["xml"] as? String
        let operations = arguments["operations"] as? [[String: Any]]
        guard xml != nil || operations != nil else { throw ClaudeError.badArguments("Give “operations” or “xml”.") }
        return try edit(diagram, page: arguments["page"] as? String) { model in
            if let xml { return try self.replaceContents(of: model, with: xml) }
            return try self.translate(operations ?? [], in: model)
        }
    }

    private func insertPreset(_ arguments: [String: Any]) throws -> ToolOutput {
        let diagram = try claudeDiagram(arguments)
        let name = try string(arguments, "preset")
        guard let preset = presets.first(where: { $0.id == name || $0.title == name }) else {
            throw ClaudeError.badArguments("No preset called “\(name)”. Use list_presets.")
        }
        let operation: [String: Any] = ["op": "insert_preset", "preset": preset.id, "x": number(arguments, "x") ?? 0, "y": number(arguments, "y") ?? 0]
        return try edit(diagram, page: arguments["page"] as? String) { try self.translate([operation], in: $0) }
    }

    /// Works out the whole change on a copy first, so an error anywhere changes nothing, then applies it as one undo step.
    private func edit(_ diagram: Diagram, page: String?, _ build: (GraphModel) throws -> ModelOperation) throws -> ToolOutput {
        let open = sessions.session(for: diagram.id)
        let session = try open ?? DiagramSession(diagram: diagram, store: store, debounce: .seconds(3600))
        if let page {
            guard let found = session.file.pages.first(where: { $0.id == page || $0.name == page }) else {
                throw ClaudeError.badArguments("There is no page “\(page)”.")
            }
            if found.id != session.currentPageID { session.select(page: found.id) }
        }
        let operation = try build(session.currentPage.model)
        var trial = session.currentPage.model
        do { try trial.apply(operation) } catch { throw ClaudeError.badArguments("The change does not fit the diagram (\(error)).") }
        try session.perform(operation, actionName: "Claude: Update")
        if open == nil { try session.flush() }
        return try json(["id": diagram.id.uuidString, "pages": summary(of: session.file)])
    }

    /// Replaces everything on the page with the cells of `xml` (its first page).
    private func replaceContents(of model: GraphModel, with xml: String) throws -> ModelOperation {
        _ = try read(xml)
        guard let layer = model.childOrder[model.rootID]?.first else { throw ClaudeError.badArguments("The page has no layer.") }
        let removals = (model.childOrder[model.rootID] ?? []).flatMap { model.childOrder[$0] ?? [] }.map(ModelOperation.remove)
        guard let paste = Clipboard.paste(xml, into: model, parent: layer, offset: .zero) else {
            throw ClaudeError.invalidDiagram("it has no shapes or edges.")
        }
        // The removals come first, so the page is emptied before the new cells go in (ids cannot clash).
        return .batch(removals + [paste.operation])
    }

    /// Turns Claude's operations into model operations. Each one is applied to a working copy, so later
    /// operations can refer to cells that earlier ones add.
    private func translate(_ operations: [[String: Any]], in start: GraphModel) throws -> ModelOperation {
        guard operations.count <= Self.maxCellsPerCall else {
            throw ClaudeError.tooLarge("A call can carry at most \(Self.maxCellsPerCall) operations.")
        }
        guard let layer = start.childOrder[start.rootID]?.first else { throw ClaudeError.badArguments("The page has no layer.") }
        var model = start
        var result: [ModelOperation] = []

        func existing(_ id: String) throws -> Cell {
            guard let cell = model.cells[id] else { throw ClaudeError.badArguments("There is no cell “\(id)”.") }
            return cell
        }
        func push(_ operation: ModelOperation) throws {
            do { try model.apply(operation) } catch { throw ClaudeError.badArguments("An operation does not fit the diagram (\(error)).") }
            result.append(operation)
        }
        func newID(_ item: [String: Any]) throws -> String {
            guard let id = item["id"] as? String else { return DiagramFile.randomPageID() }
            guard !id.isEmpty, id.count <= 100, !id.contains(where: { $0.isWhitespace || "<>&\"'".contains($0) }) else {
                throw ClaudeError.badArguments("“\(id)” is not a usable cell id.")
            }
            guard model.cells[id] == nil else { throw ClaudeError.badArguments("There is already a cell “\(id)”.") }
            return id
        }

        for item in operations {
            guard let op = item["op"] as? String else { throw ClaudeError.badArguments("Every operation needs an “op”.") }
            switch op {
            case "add_vertex":
                var cell = Cell(id: try newID(item), parent: (item["parent"] as? String) ?? layer, kind: .vertex)
                _ = try existing(cell.parent ?? layer)
                cell.value = .text(item["value"] as? String ?? "")
                cell.style = Style(item["style"] as? String ?? "")
                cell.geometry = Geometry(x: number(item, "x") ?? 0, y: number(item, "y") ?? 0, width: number(item, "width") ?? 120, height: number(item, "height") ?? 60)
                try push(.add(cell))
            case "add_edge":
                let source = try string(item, "source"), target = try string(item, "target")
                _ = try existing(source); _ = try existing(target)
                var cell = Cell(id: try newID(item), parent: (item["parent"] as? String) ?? layer, kind: .edge)
                cell.value = .text(item["value"] as? String ?? "")
                cell.style = Style(item["style"] as? String ?? "edgeStyle=orthogonalEdgeStyle;html=1;")
                cell.source = source
                cell.target = target
                cell.geometry = Geometry(relative: true)
                try push(.add(cell))
            case "set_value":
                let id = try string(item, "id")
                try push(EditCommands.setLabel(id, to: item["value"] as? String ?? "", in: model))
                _ = try existing(id)
            case "set_style":
                let id = try string(item, "id")
                _ = try existing(id)
                try push(.setStyle(id, Style(item["style"] as? String ?? "")))
            case "set_geometry":
                let id = try string(item, "id")
                var geometry = try existing(id).geometry ?? Geometry()
                if let x = number(item, "x") { geometry.x = x }
                if let y = number(item, "y") { geometry.y = y }
                if let width = number(item, "width") { geometry.width = width }
                if let height = number(item, "height") { geometry.height = height }
                try push(.setGeometry(id, geometry))
            case "move":
                let id = try string(item, "id")
                _ = try existing(id)
                try push(EditCommands.move([id], by: CGSize(width: number(item, "dx") ?? 0, height: number(item, "dy") ?? 0), in: model))
            case "remove":
                let id = try string(item, "id")
                _ = try existing(id)
                try push(EditCommands.delete([id], withConnectedEdges: true, in: model, endpoints: { _ in nil }))
            case "insert_preset":
                let name = try string(item, "preset")
                guard let preset = presets.first(where: { $0.id == name || $0.title == name }) else {
                    throw ClaudeError.badArguments("No preset called “\(name)”. Use list_presets.")
                }
                try push(try paste(preset.xml, at: item, into: model, layer: layer))
            case "add_xml":
                let xml = try string(item, "xml")
                _ = try read(xml)
                try push(try paste(xml, at: item, into: model, layer: layer))
            default:
                throw ClaudeError.badArguments("Unknown operation “\(op)”.")
            }
        }
        return .batch(result)
    }

    /// A paste whose top-left corner lands on (x, y).
    private func paste(_ xml: String, at item: [String: Any], into model: GraphModel, layer: String) throws -> ModelOperation {
        guard let snippet = try? DrawioReader.read(Data(xml.utf8)).file.pages.first?.model, let bounds = snippet.topLevelBounds() else {
            throw ClaudeError.invalidDiagram("it has no shapes or edges.")
        }
        let offset = CGSize(width: (number(item, "x") ?? bounds.minX) - bounds.minX, height: (number(item, "y") ?? bounds.minY) - bounds.minY)
        guard let pasted = Clipboard.paste(xml, into: model, parent: layer, offset: offset) else {
            throw ClaudeError.invalidDiagram("it has no shapes or edges.")
        }
        return pasted.operation
    }
}
