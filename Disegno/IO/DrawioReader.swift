import CoreGraphics
import Foundation

enum DrawioError: Error, Equatable {
    case emptyFile
    case invalidXML(String)
    /// The XML is not an `mxfile` or `mxGraphModel`.
    case notDrawio
    /// No page could be loaded.
    case noPages
}

struct DrawioReadResult: Equatable, Sendable {
    var file: DiagramFile
    /// What was skipped or repaired while loading; empty for a clean file.
    var warnings: [String]
}

enum DrawioReader {
    static func read(_ data: Data) throws -> DrawioReadResult {
        guard !data.isEmpty else { throw DrawioError.emptyFile }
        let document = try parse(data)
        guard let root = document.rootElement() else { throw DrawioError.notDrawio }
        var warnings: [String] = []

        switch root.name {
        case "mxfile":
            var pages: [DiagramPage] = []
            for (index, element) in (root.elements(forName: "diagram")).enumerated() {
                if let page = readPage(element, index: index, warnings: &warnings) {
                    pages.append(page)
                }
            }
            guard !pages.isEmpty else { throw DrawioError.noPages }
            var attributes = attributes(of: root)
            attributes["compressed"] = nil
            return DrawioReadResult(file: DiagramFile(pages: pages, attributes: attributes), warnings: warnings)
        case "mxGraphModel":
            let page = readModel(root, id: "page-1", name: "Page-1", diagramAttributes: [:], warnings: &warnings)
            return DrawioReadResult(file: DiagramFile(pages: [page]), warnings: warnings)
        default:
            throw DrawioError.notDrawio
        }
    }

    // MARK: Pages

    private static func parse(_ data: Data) throws -> XMLDocument {
        do {
            // Never resolve external entities: a diagram file must not read other files.
            return try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
        } catch {
            throw DrawioError.invalidXML(error.localizedDescription)
        }
    }

    private static func readPage(_ element: XMLElement, index: Int, warnings: inout [String]) -> DiagramPage? {
        var diagramAttributes = attributes(of: element)
        let id = diagramAttributes.removeValue(forKey: "id") ?? "page-\(index + 1)"
        let name = diagramAttributes.removeValue(forKey: "name") ?? "Page-\(index + 1)"

        if let model = element.elements(forName: "mxGraphModel").first {
            return readModel(model, id: id, name: name, diagramAttributes: diagramAttributes, warnings: &warnings)
        }

        let text = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let xml: String
        if text.hasPrefix("<") {
            xml = text
        } else {
            do {
                xml = try DrawioCompression.decompress(text)
            } catch {
                warnings.append("Page \"\(name)\" skipped: its compressed content could not be read (\(error)).")
                return nil
            }
        }
        guard let document = try? XMLDocument(xmlString: xml, options: [.nodeLoadExternalEntitiesNever]),
              let model = document.rootElement(), model.name == "mxGraphModel" else {
            warnings.append("Page \"\(name)\" skipped: its content is not a diagram.")
            return nil
        }
        return readModel(model, id: id, name: name, diagramAttributes: diagramAttributes, warnings: &warnings)
    }

    private static func readModel(
        _ element: XMLElement, id: String, name: String,
        diagramAttributes: [String: String], warnings: inout [String]
    ) -> DiagramPage {
        let model = readCells(element.elements(forName: "root").first, page: name, warnings: &warnings)
        return DiagramPage(
            id: id, name: name, model: model,
            extraAttributes: attributes(of: element), diagramAttributes: diagramAttributes
        )
    }

    // MARK: Cells

    private static let cellAttributes: Set<String> = [
        "id", "value", "style", "vertex", "edge", "parent", "source", "target",
        "collapsed", "visible", "connectable",
    ]

    private static func readCells(_ root: XMLElement?, page: String, warnings: inout [String]) -> GraphModel {
        var found: [Cell] = []
        var seen: Set<String> = []
        for element in root?.childElements ?? [] {
            guard let cell = readCell(element, page: page, warnings: &warnings) else { continue }
            if !seen.insert(cell.id).inserted {
                warnings.append("Page \"\(page)\": duplicate id \"\(cell.id)\" skipped.")
                continue
            }
            found.append(cell)
        }

        // The root is the cell without a parent.
        var rootCell: Cell?
        var rest: [Cell] = []
        for cell in found {
            if cell.parent == nil && rootCell == nil {
                rootCell = cell
            } else if cell.parent == nil {
                warnings.append("Page \"\(page)\": extra root cell \"\(cell.id)\" skipped.")
            } else {
                rest.append(cell)
            }
        }
        if rootCell == nil {
            var id = "0"
            while seen.contains(id) { id += "_" }
            warnings.append("Page \"\(page)\": no root cell, created one.")
            rootCell = Cell(id: id, parent: nil, kind: .root)
        }
        let rootID = rootCell?.id ?? "0"

        var childrenByParent: [String: [Cell]] = [:]
        for cell in rest {
            if let parent = cell.parent { childrenByParent[parent, default: []].append(cell) }
        }

        var cells: [String: Cell] = [:]
        var childOrder: [String: [String]] = [:]
        if let rootCell { cells[rootCell.id] = rootCell }
        var queue = [rootID]
        while let parentID = queue.first {
            queue.removeFirst()
            for var cell in childrenByParent.removeValue(forKey: parentID) ?? [] {
                if cell.kind == .other && parentID == rootID { cell.kind = .layer }
                cells[cell.id] = cell
                childOrder[parentID, default: []].append(cell.id)
                queue.append(cell.id)
            }
        }
        for (parent, orphans) in childrenByParent {
            for cell in orphans {
                warnings.append("Page \"\(page)\": cell \"\(cell.id)\" skipped, its parent \"\(parent)\" does not exist.")
            }
        }

        for cell in cells.values.sorted(by: { $0.id < $1.id }) {
            for terminal in [cell.source, cell.target].compactMap({ $0 }) where cells[terminal] == nil {
                warnings.append("Page \"\(page)\": edge \"\(cell.id)\" points to missing cell \"\(terminal)\".")
            }
        }
        return GraphModel(cells: cells, rootID: rootID, childOrder: childOrder)
    }

    private static func readCell(_ element: XMLElement, page: String, warnings: inout [String]) -> Cell? {
        let isWrapper = element.name == "object" || element.name == "UserObject"
        let cellElement: XMLElement
        if isWrapper {
            guard let inner = element.elements(forName: "mxCell").first else {
                warnings.append("Page \"\(page)\": \(element.name ?? "object") without a cell skipped.")
                return nil
            }
            cellElement = inner
        } else if element.name == "mxCell" {
            cellElement = element
        } else {
            return nil
        }

        var attributes = attributes(of: cellElement)
        var value = CellValue.text(attributes["value"] ?? "")
        let id: String?
        if isWrapper {
            var wrapper = Self.attributes(of: element)
            id = wrapper.removeValue(forKey: "id")
            let label = wrapper.removeValue(forKey: "label") ?? ""
            value = .object(tag: element.name ?? "object", label: label, attributes: wrapper)
        } else {
            id = attributes["id"]
        }
        guard let id, !id.isEmpty else {
            warnings.append("Page \"\(page)\": a cell without an id was skipped.")
            return nil
        }

        let kind: CellKind
        if attributes["edge"] == "1" {
            kind = .edge
        } else if attributes["vertex"] == "1" {
            kind = .vertex
        } else {
            kind = .other
        }

        var unknown = attributes
        cellAttributes.forEach { unknown[$0] = nil }

        var cell = Cell(id: id, parent: attributes["parent"], kind: kind)
        if attributes["parent"] == nil { cell.kind = .root }
        cell.value = value
        cell.style = Style(attributes["style"] ?? "")
        cell.source = attributes["source"]
        cell.target = attributes["target"]
        cell.collapsed = isTrue(attributes["collapsed"])
        cell.visible = attributes["visible"].map(isTrue) ?? true
        cell.connectable = attributes["connectable"].map(isTrue) ?? true
        cell.unknownAttributes = unknown
        if let geometry = cellElement.elements(forName: "mxGeometry").first {
            cell.geometry = readGeometry(geometry, cell: id, page: page, warnings: &warnings)
        }
        return cell
    }

    private static func readGeometry(_ element: XMLElement, cell: String, page: String, warnings: inout [String]) -> Geometry {
        func value(_ name: String, in element: XMLElement) -> Double {
            Self.number(element.attribute(forName: name)?.stringValue, name: name, cell: cell, page: page, warnings: &warnings)
        }
        func point(_ element: XMLElement) -> CGPoint {
            CGPoint(x: value("x", in: element), y: value("y", in: element))
        }

        var geometry = Geometry(
            x: value("x", in: element), y: value("y", in: element),
            width: value("width", in: element), height: value("height", in: element)
        )
        geometry.relative = isTrue(element.attribute(forName: "relative")?.stringValue)
        for child in element.childElements {
            switch (child.name, child.attribute(forName: "as")?.stringValue) {
            case ("Array", "points"):
                geometry.points = child.elements(forName: "mxPoint").map(point)
            case ("mxPoint", "sourcePoint"):
                geometry.sourcePoint = point(child)
            case ("mxPoint", "targetPoint"):
                geometry.targetPoint = point(child)
            case ("mxPoint", "offset"):
                geometry.offset = point(child)
            case ("mxRectangle", "alternateBounds"):
                geometry.alternateBounds = CGRect(
                    x: value("x", in: child), y: value("y", in: child),
                    width: value("width", in: child), height: value("height", in: child)
                )
            default:
                break
            }
        }
        return geometry
    }

    // MARK: Helpers

    private static func number(_ text: String?, name: String, cell: String, page: String, warnings: inout [String]) -> Double {
        guard let text else { return 0 }
        guard let value = Double(text), value.isFinite else {
            warnings.append("Page \"\(page)\": cell \"\(cell)\" has a bad number \(name)=\"\(text)\", used 0.")
            return 0
        }
        return value
    }

    private static func isTrue(_ text: String?) -> Bool {
        text == "1" || text == "true"
    }

    private static func attributes(of element: XMLElement) -> [String: String] {
        var result: [String: String] = [:]
        for node in element.attributes ?? [] {
            if let name = node.name { result[name] = node.stringValue ?? "" }
        }
        return result
    }
}

private extension XMLElement {
    var childElements: [XMLElement] { (children ?? []).compactMap { $0 as? XMLElement } }
}
