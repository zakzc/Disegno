import CoreGraphics
import Foundation

/// What the inspector shows for one style key across the selection.
enum StyleValue: Equatable {
    case unset
    case value(String)
    case mixed
}

/// The font style bits draw.io keeps in `fontStyle`.
enum FontStyleBit: Int {
    case bold = 1, italic = 2, underline = 4
}

enum EdgeRouting: String, CaseIterable, Identifiable {
    case straight, orthogonal, elbow, curved
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// A fill, stroke and font colour that go together (draw.io's quick style swatches).
struct QuickStyle: Equatable, Identifiable {
    var fill: String
    var stroke: String
    var font: String
    var id: String { fill + stroke }

    static let all: [QuickStyle] = [
        QuickStyle(fill: "#dae8fc", stroke: "#6c8ebf", font: "#000000"),
        QuickStyle(fill: "#d5e8d4", stroke: "#82b366", font: "#000000"),
        QuickStyle(fill: "#ffe6cc", stroke: "#d79b00", font: "#000000"),
        QuickStyle(fill: "#fff2cc", stroke: "#d6b656", font: "#000000"),
        QuickStyle(fill: "#f8cecc", stroke: "#b85450", font: "#000000"),
        QuickStyle(fill: "#e1d5e7", stroke: "#9673a6", font: "#000000"),
        QuickStyle(fill: "#f5f5f5", stroke: "#666666", font: "#333333"),
        QuickStyle(fill: "#ffffff", stroke: "#000000", font: "#000000"),
    ]
}

/// Changes to the look of cells, as model operations. These are what the Format inspector calls.
enum FormatCommands {
    private static func styled(_ ids: Set<String>, in model: GraphModel) -> [String] {
        ids.sorted().filter { id in
            guard let kind = model.cells[id]?.kind else { return false }
            return kind == .vertex || kind == .edge || kind == .other
        }
    }

    /// The value of `key` shared by the selection, `.mixed` if the cells differ.
    static func value(_ key: String, of ids: Set<String>, in model: GraphModel) -> StyleValue {
        let values = styled(ids, in: model).map { model.cells[$0]?.style[key] }
        guard let first = values.first else { return .unset }
        guard values.allSatisfy({ $0 == first }) else { return .mixed }
        return first.map(StyleValue.value) ?? .unset
    }

    /// Sets `key` on every styled cell (`nil` removes it); cells that already have the value are left alone.
    static func set(_ key: String, to value: String?, for ids: Set<String>, in model: GraphModel) -> ModelOperation {
        set([key: value], for: ids, in: model)
    }

    static func set(_ changes: [String: String?], for ids: Set<String>, in model: GraphModel) -> ModelOperation {
        var operations: [ModelOperation] = []
        for id in styled(ids, in: model) {
            guard var style = model.cells[id]?.style else { continue }
            let before = style
            for (key, value) in changes.sorted(by: { $0.key < $1.key }) { style[key] = value }
            if style != before { operations.append(.setStyle(id, style)) }
        }
        return .batch(operations)
    }

    static func setRawStyle(_ text: String, for id: String, in model: GraphModel) -> ModelOperation {
        guard let cell = model.cells[id], cell.kind != .root, cell.kind != .layer else { return .batch([]) }
        let style = Style(text)
        return style == cell.style ? .batch([]) : .setStyle(id, style)
    }

    // MARK: Font style

    /// `true` if all selected cells have the bit, `false` if none do, `nil` if they differ.
    static func fontStyleState(_ bit: FontStyleBit, of ids: Set<String>, in model: GraphModel) -> Bool? {
        let states = styled(ids, in: model).map { (Int(model.cells[$0]?.style["fontStyle"] ?? "") ?? 0) & bit.rawValue != 0 }
        guard let first = states.first, states.allSatisfy({ $0 == first }) else { return nil }
        return first
    }

    /// Turns a bit off when every cell has it, on otherwise (so a mixed selection becomes all on).
    static func toggleFontStyle(_ bit: FontStyleBit, for ids: Set<String>, in model: GraphModel) -> ModelOperation {
        let turnOn = fontStyleState(bit, of: ids, in: model) != true
        var operations: [ModelOperation] = []
        for id in styled(ids, in: model) {
            guard var style = model.cells[id]?.style else { continue }
            var bits = Int(style["fontStyle"] ?? "") ?? 0
            if turnOn { bits |= bit.rawValue } else { bits &= ~bit.rawValue }
            style["fontStyle"] = bits == 0 ? nil : String(bits)
            if style != model.cells[id]?.style { operations.append(.setStyle(id, style)) }
        }
        return .batch(operations)
    }

    // MARK: Edge routing

    static func routing(of ids: Set<String>, in model: GraphModel) -> EdgeRouting? {
        let all = styled(ids, in: model).compactMap { id -> EdgeRouting? in
            guard let style = model.cells[id]?.style, model.cells[id]?.kind == .edge else { return nil }
            if style.flag("curved") { return .curved }
            switch style["edgeStyle"] {
            case "orthogonalEdgeStyle": return .orthogonal
            case "elbowEdgeStyle": return .elbow
            default: return .straight
            }
        }
        guard let first = all.first, all.allSatisfy({ $0 == first }) else { return nil }
        return first
    }

    static func setRouting(_ routing: EdgeRouting, for ids: Set<String>, in model: GraphModel) -> ModelOperation {
        let edges = Set(ids.filter { model.cells[$0]?.kind == .edge })
        switch routing {
        case .straight: return set(["edgeStyle": nil, "curved": nil, "elbow": nil], for: edges, in: model)
        case .orthogonal: return set(["edgeStyle": "orthogonalEdgeStyle", "curved": nil], for: edges, in: model)
        case .elbow: return set(["edgeStyle": "elbowEdgeStyle", "curved": nil], for: edges, in: model)
        case .curved: return set(["edgeStyle": "orthogonalEdgeStyle", "curved": "1"], for: edges, in: model)
        }
    }

    // MARK: Quick styles

    static func apply(_ quick: QuickStyle, for ids: Set<String>, in model: GraphModel) -> ModelOperation {
        set(["fillColor": quick.fill, "strokeColor": quick.stroke, "fontColor": quick.font], for: ids, in: model)
    }
}
