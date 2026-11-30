import CoreGraphics
import Foundation

enum DrawioWriter {
    static func write(_ file: DiagramFile, compressed: Bool) throws -> Data {
        let root = Node(name: "mxfile")
        var attributes = file.attributes
        attributes["compressed"] = compressed ? "true" : "false"
        root.setAttributes(attributes)

        for page in file.pages {
            let diagram = Node(name: "diagram")
            var pageAttributes = page.diagramAttributes
            pageAttributes["id"] = page.id
            pageAttributes["name"] = page.name
            diagram.setAttributes(pageAttributes, first: ["id", "name"])

            let model = modelElement(page)
            if compressed {
                diagram.text = try DrawioCompression.compress(model.render(indent: nil))
            } else {
                diagram.children.append(model)
            }
            root.children.append(diagram)
        }
        return Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + root.render(indent: 0) + "\n").utf8)
    }

    // MARK: Model

    private static func modelElement(_ page: DiagramPage) -> Node {
        let element = Node(name: "mxGraphModel")
        element.setAttributes(page.extraAttributes)
        let root = Node(name: "root")
        element.addChild(root)
        append(page.model.rootID, of: page.model, to: root)
        return element
    }

    /// Parents come before their children; siblings keep their z-order.
    private static func append(_ id: String, of model: GraphModel, to root: Node) {
        if let cell = model.cells[id] {
            root.addChild(cellElement(cell))
        }
        for child in model.childOrder[id] ?? [] {
            append(child, of: model, to: root)
        }
    }

    private static func cellElement(_ cell: Cell) -> Node {
        let element = Node(name: "mxCell")
        var container = element  // the node written into <root>

        switch cell.value {
        case .text(let text):
            set("id", cell.id, on: element)
            if !text.isEmpty { set("value", text, on: element) }
        case .object(let tag, let label, let attributes):
            container = Node(name: tag)
            set("label", label, on: container)
            set("id", cell.id, on: container)
            for (key, value) in attributes.sorted(by: { $0.key < $1.key }) { set(key, value, on: container) }
            if tag != element.name { container.addChild(element) }
        }

        let style = cell.style.serialized()
        if !style.isEmpty { set("style", style, on: element) }
        switch cell.kind {
        case .vertex: set("vertex", "1", on: element)
        case .edge: set("edge", "1", on: element)
        case .root, .layer, .other: break
        }
        if let parent = cell.parent { set("parent", parent, on: element) }
        if let source = cell.source { set("source", source, on: element) }
        if let target = cell.target { set("target", target, on: element) }
        if cell.collapsed { set("collapsed", "1", on: element) }
        if !cell.visible { set("visible", "0", on: element) }
        if !cell.connectable { set("connectable", "0", on: element) }
        for (key, value) in cell.unknownAttributes.sorted(by: { $0.key < $1.key }) { set(key, value, on: element) }
        if let geometry = cell.geometry { element.addChild(geometryElement(geometry)) }
        return container
    }

    private static func geometryElement(_ geometry: Geometry) -> Node {
        let element = Node(name: "mxGeometry")
        for (name, value) in [("x", geometry.x), ("y", geometry.y), ("width", geometry.width), ("height", geometry.height)]
        where value != 0 {
            set(name, format(value), on: element)
        }
        if geometry.relative { set("relative", "1", on: element) }
        set("as", "geometry", on: element)

        if let rect = geometry.alternateBounds {
            let bounds = Node(name: "mxRectangle")
            for (name, value) in [("x", rect.origin.x), ("y", rect.origin.y), ("width", rect.width), ("height", rect.height)]
            where value != 0 {
                set(name, format(Double(value)), on: bounds)
            }
            set("as", "alternateBounds", on: bounds)
            element.addChild(bounds)
        }
        if let point = geometry.sourcePoint { element.addChild(pointElement(point, as: "sourcePoint")) }
        if let point = geometry.targetPoint { element.addChild(pointElement(point, as: "targetPoint")) }
        if !geometry.points.isEmpty {
            let array = Node(name: "Array")
            set("as", "points", on: array)
            for point in geometry.points { array.addChild(pointElement(point, as: nil)) }
            element.addChild(array)
        }
        if let point = geometry.offset { element.addChild(pointElement(point, as: "offset")) }
        return element
    }

    private static func pointElement(_ point: CGPoint, as role: String?) -> Node {
        let element = Node(name: "mxPoint")
        if point.x != 0 { set("x", format(Double(point.x)), on: element) }
        if point.y != 0 { set("y", format(Double(point.y)), on: element) }
        if let role { set("as", role, on: element) }
        return element
    }

    // MARK: Helpers

    /// A minimal XML element. Written by hand because `XMLDocument` leaves newlines and tabs
    /// raw inside attribute values, which a reader then turns into spaces.
    private final class Node {
        var name: String
        var attributes: [(String, String)] = []
        var children: [Node] = []
        var text: String?

        init(name: String) { self.name = name }

        func addChild(_ node: Node) { children.append(node) }

        func setAttributes(_ values: [String: String], first: [String] = []) {
            for key in first {
                if let value = values[key] { attributes.append((key, value)) }
            }
            for (key, value) in values.sorted(by: { $0.key < $1.key }) where !first.contains(key) {
                attributes.append((key, value))
            }
        }

        /// `indent == nil` renders on one line.
        func render(indent: Int?) -> String {
            let pad = indent.map { String(repeating: "  ", count: $0) } ?? ""
            var line = pad + "<" + name
            for (key, value) in attributes { line += " \(key)=\"\(Self.escape(value))\"" }
            if let text {
                return line + ">" + Self.escape(text, attribute: false) + "</" + name + ">"
            }
            if children.isEmpty { return line + "/>" }
            let separator = indent == nil ? "" : "\n"
            let inner = children.map { $0.render(indent: indent.map { $0 + 1 }) }.joined(separator: separator)
            return line + ">" + separator + inner + separator + pad + "</" + name + ">"
        }

        private static func escape(_ text: String, attribute: Bool = true) -> String {
            var result = ""
            for character in text.unicodeScalars {
                switch character {
                case "&": result += "&amp;"
                case "<": result += "&lt;"
                case ">": result += "&gt;"
                case "\"" where attribute: result += "&quot;"
                case "\n" where attribute: result += "&#xa;"
                case "\r" where attribute: result += "&#xd;"
                case "\t" where attribute: result += "&#x9;"
                default: result.unicodeScalars.append(character)
                }
            }
            return result
        }
    }

    private static func set(_ name: String, _ value: String, on node: Node) {
        node.attributes.append((name, value))
    }

    /// Whole numbers without a decimal point, as draw.io writes them.
    private static func format(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(value)
    }
}
