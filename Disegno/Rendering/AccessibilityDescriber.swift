import Foundation
import CoreGraphics

/// The words VoiceOver speaks for a cell, and where it is.
enum AccessibilityDescriber {
    struct Element: Equatable {
        var id: String
        var description: String
        /// In diagram coordinates.
        var frame: CGRect
    }

    private static let kinds: [String: String] = [
        "rectangle": "Rectangle", "rect": "Rectangle", "ellipse": "Ellipse", "rhombus": "Diamond", "triangle": "Triangle",
        "hexagon": "Hexagon", "cylinder": "Cylinder", "cylinder3": "Cylinder", "parallelogram": "Parallelogram",
        "trapezoid": "Trapezoid", "cloud": "Cloud", "document": "Document", "process": "Process", "note": "Note",
        "text": "Text", "image": "Image", "label": "Label", "swimlane": "Swimlane", "actor": "Actor", "step": "Step",
        "line": "Line", "curlyBracket": "Brace", "singleArrow": "Arrow", "doubleArrow": "Double arrow",
    ]

    static func kind(of cell: Cell) -> String {
        if cell.kind == .edge { return "Connector" }
        let name = cell.style["shape"] ?? cell.style.baseName ?? "rectangle"
        if let known = kinds[name] {
            return known == "Rectangle" && cell.style.flag("rounded") ? "Rounded rectangle" : known
        }
        return name.lowercased().hasPrefix("mxgraph.") ? "Shape" : name.prefix(1).uppercased() + name.dropFirst()
    }

    /// "Rectangle, Start, connected to Step" for a shape; "Connector from Start to Step" for a connector.
    static func describe(_ id: String, in model: GraphModel) -> String? {
        guard let cell = model.cells[id], cell.kind == .vertex || cell.kind == .edge || cell.kind == .other else { return nil }
        func name(_ id: String?) -> String {
            guard let id, let other = model.cells[id] else { return "nothing" }
            let label = model.plainLabel(of: other).trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? kind(of: other).lowercased() : label
        }
        let label = model.plainLabel(of: cell).trimmingCharacters(in: .whitespacesAndNewlines)
        if cell.kind == .edge {
            var parts = [label.isEmpty ? "Connector" : "Connector \(label)"]
            if cell.source != nil || cell.target != nil { parts[0] += " from \(name(cell.source)) to \(name(cell.target))" }
            return parts[0]
        }
        var parts = [kind(of: cell)]
        if !label.isEmpty { parts.append(label) }
        let neighbors = model.cells.values.compactMap { edge -> String? in
            guard edge.kind == .edge else { return nil }
            if edge.source == id { return edge.target }
            if edge.target == id { return edge.source }
            return nil
        }
        let names = model.drawOrder().filter { neighbors.contains($0) }.map { name($0) }
        if !names.isEmpty { parts.append("connected to " + names.joined(separator: ", ")) }
        return parts.joined(separator: ", ")
    }

    /// One element per visible shape and connector, in drawing order.
    static func elements(in renderer: DiagramRenderer) -> [Element] {
        let model = renderer.model
        return model.drawOrder().compactMap { id in
            guard model.isVisible(id), let cell = model.cells[id], cell.kind == .vertex || cell.kind == .edge,
                  let description = describe(id, in: model) else { return nil }
            if let frame = renderer.bounds(of: id) { return Element(id: id, description: description, frame: frame) }
            guard let points = renderer.route(of: id)?.points, let first = points.first else { return nil }
            let frame = points.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            return Element(id: id, description: description, frame: frame.insetBy(dx: -4, dy: -4))
        }
    }
}
