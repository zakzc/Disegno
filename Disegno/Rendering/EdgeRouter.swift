import CoreGraphics

struct RoutedEdge: Equatable, Sendable {
    /// The polyline from the source end to the target end, in page coordinates.
    var points: [CGPoint]
    /// Draw the line as a smooth curve through `points` (`curved=1`).
    var isCurved: Bool
}

/// Computes where an edge runs (ports of `mxEdgeStyle`: straight, elbow, entity relation, loop;
/// the orthogonal router is a simplified version of `OrthConnector`).
enum EdgeRouter {
    private struct Terminal {
        var bounds: CGRect
        var kind: Perimeter.Kind
    }

    private enum Side {
        case north, south, east, west
        var isHorizontal: Bool { self == .east || self == .west }
        var opposite: Side {
            switch self {
            case .north: .south
            case .south: .north
            case .east: .west
            case .west: .east
            }
        }
    }

    private static let loopSize: CGFloat = 20
    private static let entitySegment: CGFloat = 30
    private static let uTurnDistance: CGFloat = 20

    static func route(_ edge: Cell, in model: GraphModel) -> RoutedEdge? {
        let geometry = edge.geometry ?? Geometry()
        let origin = parentOrigin(of: edge, in: model)
        func shifted(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + origin.x, y: point.y + origin.y) }

        let source = terminal(edge.source, in: model)
        let target = terminal(edge.target, in: model)
        let sourcePoint = geometry.sourcePoint.map(shifted)
        let targetPoint = geometry.targetPoint.map(shifted)
        guard source != nil || sourcePoint != nil, target != nil || targetPoint != nil else { return nil }

        let waypoints = geometry.points.map(shifted)
        let style = edge.style
        let curved = style["curved"] == "1"

        if let source, let target, edge.source == edge.target {
            _ = target
            return RoutedEdge(points: loop(source.bounds), isCurved: curved)
        }

        let exitPoint = constraint(source, style["exitX"], style["exitY"], style["exitDx"], style["exitDy"])
        let entryPoint = constraint(target, style["entryX"], style["entryY"], style["entryDx"], style["entryDy"])

        switch style["edgeStyle"] {
        case "orthogonalEdgeStyle":
            if let source, let target {
                let points = orthogonal(source, target, waypoints.first, exitPoint, entryPoint, style)
                return RoutedEdge(points: points, isCurved: curved)
            }
        case "elbowEdgeStyle":
            if let source, let target {
                let routing = elbow(source.bounds, target.bounds, waypoints.first, style["elbow"] == "vertical")
                let points = ends(source, target, sourcePoint, targetPoint, exitPoint, entryPoint, via: routing)
                return RoutedEdge(points: points, isCurved: curved)
            }
        case "entityRelationEdgeStyle":
            if let source, let target {
                return RoutedEdge(points: entityRelation(source.bounds, target.bounds), isCurved: curved)
            }
        default:
            break
        }

        let points = ends(source, target, sourcePoint, targetPoint, exitPoint, entryPoint, via: waypoints)
        return RoutedEdge(points: points, isCurved: curved)
    }

    // MARK: Terminals

    private static func terminal(_ id: String?, in model: GraphModel) -> Terminal? {
        guard let id, let cell = model.cells[id], let bounds = model.absoluteBounds(of: id) else { return nil }
        return Terminal(bounds: bounds, kind: Perimeter.Kind(style: cell.style))
    }

    private static func parentOrigin(of edge: Cell, in model: GraphModel) -> CGPoint {
        guard let parent = edge.parent, let bounds = model.absoluteBounds(of: parent) else { return .zero }
        return bounds.origin
    }

    private static func constraint(
        _ terminal: Terminal?, _ x: String?, _ y: String?, _ dx: String?, _ dy: String?
    ) -> CGPoint? {
        guard let terminal, let x = x.flatMap(Double.init), let y = y.flatMap(Double.init) else { return nil }
        let b = terminal.bounds
        return CGPoint(
            x: b.minX + CGFloat(x) * b.width + CGFloat(dx.flatMap(Double.init) ?? 0),
            y: b.minY + CGFloat(y) * b.height + CGFloat(dy.flatMap(Double.init) ?? 0)
        )
    }

    /// Start and end points for a line through `via`: each end leaves its shape toward the next point.
    private static func ends(
        _ source: Terminal?, _ target: Terminal?, _ sourcePoint: CGPoint?, _ targetPoint: CGPoint?,
        _ exit: CGPoint?, _ entry: CGPoint?, via: [CGPoint]
    ) -> [CGPoint] {
        func center(_ terminal: Terminal) -> CGPoint { CGPoint(x: terminal.bounds.midX, y: terminal.bounds.midY) }
        let towardTarget = via.first ?? target.map(center) ?? targetPoint ?? .zero
        let towardSource = via.last ?? source.map(center) ?? sourcePoint ?? .zero

        let start = exit
            ?? source.map { Perimeter.point($0.kind, in: $0.bounds, toward: towardTarget) }
            ?? sourcePoint ?? .zero
        let end = entry
            ?? target.map { Perimeter.point($0.kind, in: $0.bounds, toward: towardSource) }
            ?? targetPoint ?? .zero
        return [start] + via + [end]
    }

    // MARK: Styles

    private static func loop(_ b: CGRect) -> [CGPoint] {
        let top = b.midY - b.height / 4, bottom = b.midY + b.height / 4
        let x = b.maxX + loopSize
        return [CGPoint(x: b.maxX, y: top), CGPoint(x: x, y: top), CGPoint(x: x, y: bottom), CGPoint(x: b.maxX, y: bottom)]
    }

    private static func entityRelation(_ s: CGRect, _ t: CGRect) -> [CGPoint] {
        let y0 = s.midY, ye = t.midY
        let facing = s.maxX <= t.minX || t.maxX <= s.minX
        if facing {
            let forward = s.maxX <= t.minX
            let x0 = forward ? s.maxX : s.minX
            let xe = forward ? t.minX : t.maxX
            let x1 = x0 + (forward ? entitySegment : -entitySegment)
            return [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0), CGPoint(x: x1, y: ye), CGPoint(x: xe, y: ye)]
        }
        // Overlapping columns: leave and enter on the left side.
        let x0 = s.minX, xe = t.minX
        let x1 = min(x0, xe) - entitySegment
        return [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0), CGPoint(x: x1, y: ye), CGPoint(x: xe, y: ye)]
    }

    /// `mxEdgeStyle.ElbowConnector`: the bend points between the two shapes.
    private static func elbow(_ s: CGRect, _ t: CGRect, _ hint: CGPoint?, _ preferVertical: Bool) -> [CGPoint] {
        var vertical = false, horizontal = false
        if let hint {
            let left = min(s.minX, t.minX), right = max(s.maxX, t.maxX)
            let top = min(s.minY, t.minY), bottom = max(s.maxY, t.maxY)
            vertical = hint.y < top || hint.y > bottom
            horizontal = hint.x < left || hint.x > right
        } else {
            vertical = min(s.maxX, t.maxX) > max(s.minX, t.minX)
            if !vertical { horizontal = min(s.maxY, t.maxY) > max(s.minY, t.minY) }
        }
        let useVertical = !horizontal && (vertical || preferVertical)
        return useVertical ? topToBottom(s, t, hint) : sideToSide(s, t, hint)
    }

    private static func sideToSide(_ s: CGRect, _ t: CGRect, _ hint: CGPoint?) -> [CGPoint] {
        let l = max(s.minX, t.minX), r = min(s.maxX, t.maxX)
        let x = hint?.x ?? (r + (l - r) / 2).rounded()
        var y1 = s.midY, y2 = t.midY
        if let hint {
            if hint.y >= s.minY, hint.y <= s.maxY { y1 = hint.y }
            if hint.y >= t.minY, hint.y <= t.maxY { y2 = hint.y }
        }
        var result: [CGPoint] = []
        func free(_ p: CGPoint) -> Bool { !s.contains(p) && !t.contains(p) }
        if free(CGPoint(x: x, y: y1)) { result.append(CGPoint(x: x, y: y1)) }
        if free(CGPoint(x: x, y: y2)) { result.append(CGPoint(x: x, y: y2)) }
        if result.count == 1 {
            if let hint {
                if free(CGPoint(x: x, y: hint.y)) { result.append(CGPoint(x: x, y: hint.y)) }
            } else {
                let top = max(s.minY, t.minY), bottom = min(s.maxY, t.maxY)
                result.append(CGPoint(x: x, y: top + (bottom - top) / 2))
            }
        }
        return result
    }

    private static func topToBottom(_ s: CGRect, _ t: CGRect, _ hint: CGPoint?) -> [CGPoint] {
        let top = max(s.minY, t.minY), bottom = min(s.maxY, t.maxY)
        let y = hint?.y ?? (bottom + (top - bottom) / 2).rounded()
        var x1 = s.midX, x2 = t.midX
        if let hint {
            if hint.x >= s.minX, hint.x <= s.maxX { x1 = hint.x }
            if hint.x >= t.minX, hint.x <= t.maxX { x2 = hint.x }
        }
        var result: [CGPoint] = []
        func free(_ p: CGPoint) -> Bool { !s.contains(p) && !t.contains(p) }
        if free(CGPoint(x: x1, y: y)) { result.append(CGPoint(x: x1, y: y)) }
        if free(CGPoint(x: x2, y: y)) { result.append(CGPoint(x: x2, y: y)) }
        if result.count == 1 {
            if let hint {
                if free(CGPoint(x: hint.x, y: y)) { result.append(CGPoint(x: hint.x, y: y)) }
            } else {
                let left = max(s.minX, t.minX), right = min(s.maxX, t.maxX)
                result.append(CGPoint(x: left + (right - left) / 2, y: y))
            }
        }
        return result
    }

    // MARK: Orthogonal (simplified OrthConnector)

    private static func orthogonal(
        _ source: Terminal, _ target: Terminal, _ hint: CGPoint?,
        _ exit: CGPoint?, _ entry: CGPoint?, _ style: Style
    ) -> [CGPoint] {
        let s = source.bounds, t = target.bounds
        let exitSide = exit.map { side(of: $0, in: s) } ?? defaultSides(s, t).exit
        let entrySide = entry.map { side(of: $0, in: t) } ?? (exit == nil ? defaultSides(s, t).entry : exitSide.opposite)

        let start = exit ?? midpoint(of: exitSide, in: s)
        let end = entry ?? midpoint(of: entrySide, in: t)

        if exitSide.isHorizontal && entrySide.isHorizontal {
            return horizontalRoute(start, end, exitSide, entrySide, hint?.x)
        }
        if !exitSide.isHorizontal && !entrySide.isHorizontal {
            return verticalRoute(start, end, exitSide, entrySide, hint?.y)
        }
        if exitSide.isHorizontal {
            return [start, CGPoint(x: end.x, y: start.y), end]
        }
        return [start, CGPoint(x: start.x, y: end.y), end]
    }

    private static func defaultSides(_ s: CGRect, _ t: CGRect) -> (exit: Side, entry: Side) {
        let overlapX = s.minX < t.maxX && t.minX < s.maxX
        let overlapY = s.minY < t.maxY && t.minY < s.maxY
        if overlapX && !overlapY {
            return t.minY >= s.maxY ? (.south, .north) : (.north, .south)
        }
        let toTheRight = t.midX >= s.midX
        return toTheRight ? (.east, .west) : (.west, .east)
    }

    private static func side(of point: CGPoint, in bounds: CGRect) -> Side {
        let distances: [(Side, CGFloat)] = [
            (.west, abs(point.x - bounds.minX)), (.east, abs(point.x - bounds.maxX)),
            (.north, abs(point.y - bounds.minY)), (.south, abs(point.y - bounds.maxY)),
        ]
        return distances.min { $0.1 < $1.1 }?.0 ?? .east
    }

    private static func midpoint(of side: Side, in b: CGRect) -> CGPoint {
        switch side {
        case .north: CGPoint(x: b.midX, y: b.minY)
        case .south: CGPoint(x: b.midX, y: b.maxY)
        case .east: CGPoint(x: b.maxX, y: b.midY)
        case .west: CGPoint(x: b.minX, y: b.midY)
        }
    }

    /// Both ends horizontal. `entrySide` is the side of the target the line arrives on.
    private static func horizontalRoute(_ s: CGPoint, _ e: CGPoint, _ exit: Side, _ entry: Side, _ hint: CGFloat?) -> [CGPoint] {
        let goingEast = exit == .east
        let facing = exit != entry
        let reachable = goingEast ? e.x >= s.x : e.x <= s.x
        if facing && reachable {
            if abs(s.y - e.y) < 0.01 && hint == nil { return [s, e] }
            let mid = hint ?? (s.x + e.x) / 2
            return [s, CGPoint(x: mid, y: s.y), CGPoint(x: mid, y: e.y), e]
        }
        if !facing {
            // Both on the same side: go around the outer edge.
            let x = (goingEast ? max(s.x, e.x) + uTurnDistance : min(s.x, e.x) - uTurnDistance)
            return [s, CGPoint(x: x, y: s.y), CGPoint(x: x, y: e.y), e]
        }
        // Facing but the target is behind: leave, turn around the middle, and come back.
        let out = s.x + (goingEast ? uTurnDistance : -uTurnDistance)
        let back = e.x + (goingEast ? -uTurnDistance : uTurnDistance)
        let midY = (s.y + e.y) / 2
        return [s, CGPoint(x: out, y: s.y), CGPoint(x: out, y: midY), CGPoint(x: back, y: midY), CGPoint(x: back, y: e.y), e]
    }

    private static func verticalRoute(_ s: CGPoint, _ e: CGPoint, _ exit: Side, _ entry: Side, _ hint: CGFloat?) -> [CGPoint] {
        let goingSouth = exit == .south
        let facing = exit != entry
        let reachable = goingSouth ? e.y >= s.y : e.y <= s.y
        if facing && reachable {
            if abs(s.x - e.x) < 0.01 && hint == nil { return [s, e] }
            let mid = hint ?? (s.y + e.y) / 2
            return [s, CGPoint(x: s.x, y: mid), CGPoint(x: e.x, y: mid), e]
        }
        if !facing {
            let y = (goingSouth ? max(s.y, e.y) + uTurnDistance : min(s.y, e.y) - uTurnDistance)
            return [s, CGPoint(x: s.x, y: y), CGPoint(x: e.x, y: y), e]
        }
        let out = s.y + (goingSouth ? uTurnDistance : -uTurnDistance)
        let back = e.y + (goingSouth ? -uTurnDistance : uTurnDistance)
        let midX = (s.x + e.x) / 2
        return [s, CGPoint(x: s.x, y: out), CGPoint(x: midX, y: out), CGPoint(x: midX, y: back), CGPoint(x: e.x, y: back), e]
    }
}
