import CoreGraphics

/// The four sides where hover arrows and connection points sit.
enum ConnectionSide: CaseIterable, Hashable, Sendable {
    case north, east, south, west

    func point(in bounds: CGRect) -> CGPoint {
        switch self {
        case .north: CGPoint(x: bounds.midX, y: bounds.minY)
        case .east: CGPoint(x: bounds.maxX, y: bounds.midY)
        case .south: CGPoint(x: bounds.midX, y: bounds.maxY)
        case .west: CGPoint(x: bounds.minX, y: bounds.midY)
        }
    }

    var opposite: ConnectionSide {
        switch self {
        case .north: .south
        case .south: .north
        case .east: .west
        case .west: .east
        }
    }

    /// The `exitX`/`entryX` and `exitY`/`entryY` fractions draw.io stores for this side.
    var constraint: (x: String, y: String) {
        switch self {
        case .north: ("0.5", "0")
        case .east: ("1", "0.5")
        case .south: ("0.5", "1")
        case .west: ("0", "0.5")
        }
    }
}

enum ConnectionPoints {
    /// The side whose connection point is within `tolerance` of `point`, if any.
    static func side(near point: CGPoint, in bounds: CGRect, tolerance: CGFloat) -> ConnectionSide? {
        var best: (ConnectionSide, CGFloat)?
        for side in ConnectionSide.allCases {
            let p = side.point(in: bounds)
            let distance = ((p.x - point.x) * (p.x - point.x) + (p.y - point.y) * (p.y - point.y)).squareRoot()
            if distance <= tolerance, best.map({ distance < $0.1 }) ?? true { best = (side, distance) }
        }
        return best?.0
    }
}

/// How the look of shapes and edges is remembered as a default for new ones.
enum DefaultStyles {
    static let edge = "edgeStyle=orthogonalEdgeStyle;rounded=0;orthogonalLoop=1;jettySize=auto;html=1;"

    /// Style keys that describe how something looks (not what shape it is).
    static let visualKeys: Set<String> = [
        "fillColor", "strokeColor", "strokeWidth", "fontColor", "fontSize", "fontFamily", "fontStyle",
        "gradientColor", "gradientDirection", "opacity", "shadow", "dashed", "dashPattern", "rounded",
        "endArrow", "startArrow", "endFill", "startFill", "endSize", "startSize", "edgeStyle", "curved",
    ]

    /// `style` plus whatever `defaults` sets that `style` leaves out; the style's own values win.
    static func merged(_ style: Style, with defaults: String?) -> Style {
        guard let defaults, !defaults.isEmpty else { return style }
        var result = style
        for entry in Style(defaults).entries {
            guard let value = entry.value, result[entry.key] == nil else { continue }
            result[entry.key] = value
        }
        return result
    }

    /// The look of a selected shape, as a style string to use as the default.
    static func visualStyle(from style: Style) -> String {
        Style(baseName: nil, entries: style.entries.filter { visualKeys.contains($0.key) && $0.value != nil }).serialized()
    }
}

extension EditCommands {
    enum EdgeEnd: Sendable { case source, target }

    enum Terminal: Sendable {
        case shape(String, side: ConnectionSide?)
        case point(CGPoint)
    }

    struct ConnectResult {
        var operation: ModelOperation
        var edgeID: String
    }

    struct CloneResult {
        var operation: ModelOperation
        var cloneID: String
        var edgeID: String
    }

    // MARK: Connect

    /// An edge between two shapes. It lives in the lowest container that holds both.
    static func connect(
        from source: String, to target: String, style: String? = nil, in model: GraphModel,
        makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> ConnectResult? {
        guard let first = model.cells[source], let second = model.cells[target],
              [CellKind.vertex, .other].contains(first.kind), [CellKind.vertex, .other].contains(second.kind),
              let parent = commonParent(source, target, in: model) else { return nil }
        var id = makeID()
        while model.cells[id] != nil { id = makeID() }
        let edge = Cell(
            id: id, parent: parent, value: .text(""), style: Style(style ?? DefaultStyles.edge), kind: .edge,
            geometry: Geometry(relative: true), source: source, target: target
        )
        return ConnectResult(operation: .add(edge), edgeID: id)
    }

    /// An edge that starts at a shape and ends in free space at `point` (page coordinates).
    static func connectToPoint(
        from source: String, at point: CGPoint, style: String? = nil, in model: GraphModel,
        makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> ConnectResult? {
        guard let cell = model.cells[source], [CellKind.vertex, .other].contains(cell.kind), let parent = cell.parent else { return nil }
        var id = makeID()
        while model.cells[id] != nil { id = makeID() }
        let origin = model.absoluteBounds(of: parent)?.origin ?? .zero
        var geometry = Geometry(relative: true)
        geometry.targetPoint = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        let edge = Cell(id: id, parent: parent, value: .text(""), style: Style(style ?? DefaultStyles.edge), kind: .edge, geometry: geometry, source: source)
        return ConnectResult(operation: .add(edge), edgeID: id)
    }

    /// A copy of a shape placed beside it (where the hover arrow points), joined to it by an edge.
    static func cloneAndConnect(
        _ source: String, side: ConnectionSide, gap: CGFloat = 60, edgeStyle: String? = nil, in model: GraphModel,
        makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> CloneResult? {
        guard let cell = model.cells[source], cell.kind == .vertex, let geometry = cell.geometry, !geometry.relative else { return nil }
        let width = CGFloat(geometry.width) + gap, height = CGFloat(geometry.height) + gap
        let offset: CGSize
        switch side {
        case .east: offset = CGSize(width: width, height: 0)
        case .west: offset = CGSize(width: -width, height: 0)
        case .south: offset = CGSize(width: 0, height: height)
        case .north: offset = CGSize(width: 0, height: -height)
        }
        guard let copy = Clipboard.duplicate([source], in: model, offset: offset, makeID: makeID), let cloneID = copy.selection.first else { return nil }
        var after = model
        guard (try? after.apply(copy.operation)) != nil,
              let edge = connect(from: source, to: cloneID, style: edgeStyle, in: after, makeID: makeID) else { return nil }
        return CloneResult(operation: .batch([copy.operation, edge.operation]), cloneID: cloneID, edgeID: edge.edgeID)
    }

    // MARK: Reconnect

    /// Moves one end of an edge to another shape (optionally at a side) or to a free point.
    static func reconnect(_ edgeID: String, end: EdgeEnd, to terminal: Terminal, in model: GraphModel) -> ModelOperation {
        guard let edge = model.cells[edgeID], edge.kind == .edge else { return .batch([]) }
        var style = edge.style
        let prefix = end == .source ? "exit" : "entry"
        for key in ["X", "Y", "Dx", "Dy"] { style[prefix + key] = nil }
        var geometry = edge.geometry ?? Geometry(relative: true)
        var source = edge.source, target = edge.target

        switch terminal {
        case .shape(let id, let side):
            guard let shape = model.cells[id], shape.kind == .vertex || shape.kind == .other else { return .batch([]) }
            if let side {
                style[prefix + "X"] = side.constraint.x
                style[prefix + "Y"] = side.constraint.y
            }
            if end == .source { source = id; geometry.sourcePoint = nil } else { target = id; geometry.targetPoint = nil }
        case .point(let page):
            let origin = parentOrigin(of: edge, in: model)
            let local = CGPoint(x: page.x - origin.x, y: page.y - origin.y)
            if end == .source { source = nil; geometry.sourcePoint = local } else { target = nil; geometry.targetPoint = local }
        }
        return .batch([.setStyle(edgeID, style), .setGeometry(edgeID, geometry), .setTerminals(edgeID, source: source, target: target)])
    }

    // MARK: Waypoints

    /// Adds a bend at `point` (page coordinates) on the part of the line it is nearest to.
    static func addWaypoint(_ edgeID: String, at point: CGPoint, route: [CGPoint], in model: GraphModel) -> ModelOperation {
        guard let edge = model.cells[edgeID], edge.kind == .edge, var geometry = edge.geometry,
              let start = route.first, let end = route.last, route.count >= 2 else { return .batch([]) }
        let origin = parentOrigin(of: edge, in: model)
        let existing = geometry.points.map { CGPoint(x: $0.x + origin.x, y: $0.y + origin.y) }
        let line = [start] + existing + [end]
        var index = 0
        var best = CGFloat.greatestFiniteMagnitude
        for (i, (a, b)) in zip(line, line.dropFirst()).enumerated() {
            let distance = distanceToSegment(point, a, b)
            if distance < best { best = distance; index = i }
        }
        geometry.points.insert(CGPoint(x: point.x - origin.x, y: point.y - origin.y), at: index)
        return .setGeometry(edgeID, geometry)
    }

    static func moveWaypoint(_ edgeID: String, index: Int, to point: CGPoint, in model: GraphModel) -> ModelOperation {
        guard let edge = model.cells[edgeID], edge.kind == .edge, var geometry = edge.geometry,
              geometry.points.indices.contains(index) else { return .batch([]) }
        let origin = parentOrigin(of: edge, in: model)
        geometry.points[index] = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        return .setGeometry(edgeID, geometry)
    }

    static func removeWaypoint(_ edgeID: String, index: Int, in model: GraphModel) -> ModelOperation {
        guard let edge = model.cells[edgeID], edge.kind == .edge, var geometry = edge.geometry,
              geometry.points.indices.contains(index) else { return .batch([]) }
        geometry.points.remove(at: index)
        return .setGeometry(edgeID, geometry)
    }

    static func clearWaypoints(_ edgeID: String, in model: GraphModel) -> ModelOperation {
        guard let edge = model.cells[edgeID], edge.kind == .edge, var geometry = edge.geometry, !geometry.points.isEmpty else { return .batch([]) }
        geometry.points = []
        return .setGeometry(edgeID, geometry)
    }

    // MARK: Edge label

    /// Stores a label position as "how far along the line, and how far beside it" (the inverse of `EdgePath.labelPoint`).
    static func moveEdgeLabel(_ edgeID: String, to point: CGPoint, route: [CGPoint], in model: GraphModel) -> ModelOperation {
        guard let edge = model.cells[edgeID], edge.kind == .edge, var geometry = edge.geometry, route.count >= 2 else { return .batch([]) }
        var lengths: [CGFloat] = []
        for (a, b) in zip(route, route.dropFirst()) { lengths.append(hypot(b.x - a.x, b.y - a.y)) }
        let total = lengths.reduce(0, +)
        guard total > 0 else { return .batch([]) }

        var best = (distance: CGFloat.greatestFiniteMagnitude, along: CGFloat(0), side: CGFloat(0))
        var travelled: CGFloat = 0
        for (index, length) in lengths.enumerated() {
            defer { travelled += length }
            guard length > 0 else { continue }
            let a = route[index], b = route[index + 1]
            let direction = CGPoint(x: (b.x - a.x) / length, y: (b.y - a.y) / length)
            let t = max(0, min(length, (point.x - a.x) * direction.x + (point.y - a.y) * direction.y))
            let base = CGPoint(x: a.x + direction.x * t, y: a.y + direction.y * t)
            let distance = hypot(point.x - base.x, point.y - base.y)
            if distance < best.distance {
                let side = (point.x - base.x) * -direction.y + (point.y - base.y) * direction.x
                best = (distance, travelled + t, side)
            }
        }
        geometry.relative = true
        geometry.x = Double(best.along / total * 2 - 1)
        geometry.y = Double(best.side)
        geometry.offset = nil
        return .setGeometry(edgeID, geometry)
    }

    // MARK: Helpers

    private static func commonParent(_ first: String, _ second: String, in model: GraphModel) -> String? {
        func chain(_ id: String) -> [String] {
            var result: [String] = []
            var current = model.cells[id]?.parent
            var steps = 0
            while let parent = current, steps < 100_000 {
                result.append(parent)
                current = model.cells[parent]?.parent
                steps += 1
            }
            return result
        }
        let other = Set(chain(second))
        return chain(first).first { other.contains($0) && model.cells[$0]?.kind != .root }
    }

    private static func parentOrigin(of cell: Cell, in model: GraphModel) -> CGPoint {
        guard let parent = cell.parent, let bounds = model.absoluteBounds(of: parent) else { return .zero }
        return bounds.origin
    }

    private static func distanceToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        let t = lengthSquared == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }
}
