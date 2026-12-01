import CoreGraphics

extension DiagramRenderer {
    /// Shapes that are hit anywhere inside their bounds although they have no fill.
    private static let solidHitShapes: Set<String> = ["text", "image"]
    private static let noFillByDefault: Set<String> = ["text", "group", "line", "image"]

    /// The topmost visible cell at `point` (page coordinates). `tolerance` is how far from a line or
    /// outline still counts as a hit, in page units (pass a few screen points divided by the zoom).
    func hitTest(_ point: CGPoint, tolerance: CGFloat = 3) -> String? {
        for entry in entries.reversed() where !entry.isLocked {
            // Far from the shape or line: no need to look at it closely.
            if !entry.isRotated, !entry.box.insetBy(dx: -tolerance, dy: -tolerance).contains(point) { continue }
            guard let cell = model.cells[entry.id] else { continue }
            if entry.isEdge {
                if let route = route(of: entry.id), distance(from: point, toPolyline: route.points) <= tolerance { return entry.id }
            } else if hits(cell, bounds: entry.box, point: point, tolerance: tolerance) {
                return entry.id
            }
        }
        return nil
    }

    /// The top-level visible cells that lie completely inside `rect` (the rubber band), back to front.
    func cells(in rect: CGRect) -> [String] {
        var result: [String] = []
        for layer in model.childOrder[model.rootID] ?? [] {
            for id in model.childOrder[layer] ?? [] where model.isVisible(id) && !model.isLocked(id) {
                guard let cell = model.cells[id] else { continue }
                switch cell.kind {
                case .edge:
                    guard let route = route(of: id), !route.points.isEmpty else { continue }
                    let box = route.points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
                    if rect.contains(box) { result.append(id) }
                case .vertex, .other:
                    if let bounds = bounds(of: id), rect.contains(bounds) { result.append(id) }
                case .root, .layer:
                    continue
                }
            }
        }
        return result
    }

    /// What a click on `hit` selects: the outermost group below any selected ancestor, else the cell itself.
    /// The first click inside a group selects the group; a second click reaches the child.
    /// Containers such as swimlanes are not groups, so their children are selected directly.
    func selectionTarget(for hit: String, selection: Set<String>) -> String {
        if selection.contains(hit) { return hit }
        var ancestors: [String] = []
        var current = model.cells[hit]?.parent
        var steps = 0
        while let id = current, let cell = model.cells[id], cell.kind != .layer, cell.kind != .root, steps < 100_000 {
            ancestors.append(id)
            current = cell.parent
            steps += 1
        }
        // Outermost first. A click that lands below an already selected ancestor goes one level deeper.
        let chain = Array(ancestors.reversed())
        let start = (chain.lastIndex { selection.contains($0) }).map { $0 + 1 } ?? 0
        for id in chain[start...] {
            guard let style = model.cells[id]?.style else { continue }
            if (style["shape"] ?? style.baseName) == "group" { return id }
        }
        return hit
    }

    // MARK: Private

    private func hits(_ cell: Cell, bounds: CGRect, point: CGPoint, tolerance: CGFloat) -> Bool {
        let style = cell.style
        let center = CGPoint(x: bounds.midX, y: bounds.midY)

        // Undo the shape's rotation and flip, so the test runs on the unrotated shape.
        var local = point
        let rotation = style.number("rotation", 0) * .pi / 180
        if rotation != 0 {
            let dx = point.x - center.x, dy = point.y - center.y
            local = CGPoint(x: center.x + dx * cos(-rotation) - dy * sin(-rotation), y: center.y + dx * sin(-rotation) + dy * cos(-rotation))
        }
        if style.flag("flipH") { local.x = 2 * center.x - local.x }
        if style.flag("flipV") { local.y = 2 * center.y - local.y }

        guard bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(local) else { return false }

        let shapeName = style["shape"] ?? style.baseName ?? "rectangle"
        if Self.solidHitShapes.contains(shapeName) { return bounds.contains(local) }

        let geometry = ShapeRegistry.geometry(for: style, in: bounds, library: library)
        let noFill = Self.noFillByDefault.contains(shapeName) && style["fillColor"] == nil
        let hasFill = !noFill && ColorResolver.resolve(style["fillColor"], role: .fill, palette: palette) != nil

        if let header = geometry.headerHeight {
            // A swimlane is solid only where it is filled: always the header, the body only with `swimlaneFillColor`.
            let size = geometry.hasHorizontalHeader ? min(header, bounds.height) : min(header, bounds.width)
            let headerRect = geometry.hasHorizontalHeader
                ? CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: size)
                : CGRect(x: bounds.minX, y: bounds.minY, width: size, height: bounds.height)
            if headerRect.contains(local) { return true }
            if style["swimlaneFillColor"] != nil, bounds.contains(local) { return true }
            return nearOutline(geometry, local, tolerance: tolerance, strokeWidth: style.number("strokeWidth", 1))
        }
        if hasFill, geometry.fill.contains(local) { return true }
        return nearOutline(geometry, local, tolerance: tolerance, strokeWidth: style.number("strokeWidth", 1))
    }

    private func nearOutline(_ geometry: ShapeGeometry, _ point: CGPoint, tolerance: CGFloat, strokeWidth: CGFloat) -> Bool {
        let width = max(2 * tolerance, strokeWidth)
        var paths = geometry.strokesOutline ? [geometry.fill] : []
        paths.append(contentsOf: geometry.lines)
        return paths.contains { path in
            path.copy(strokingWithWidth: width, lineCap: .butt, lineJoin: .miter, miterLimit: 10).contains(point)
        }
    }

    private func distance(from point: CGPoint, toPolyline points: [CGPoint]) -> CGFloat {
        guard points.count >= 2 else { return .greatestFiniteMagnitude }
        var best = CGFloat.greatestFiniteMagnitude
        for (a, b) in zip(points, points.dropFirst()) {
            let dx = b.x - a.x, dy = b.y - a.y
            let lengthSquared = dx * dx + dy * dy
            let t = lengthSquared == 0 ? 0 : max(0, min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / lengthSquared))
            let nearest = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
            best = min(best, ((point.x - nearest.x) * (point.x - nearest.x) + (point.y - nearest.y) * (point.y - nearest.y)).squareRoot())
        }
        return best
    }
}

extension DiagramRenderer {
    /// Swimlanes, frames and other containers accept dropped shapes as children.
    static func isContainer(_ style: Style) -> Bool {
        style.flag("container") || (style["shape"] ?? style.baseName) == "swimlane"
    }

    /// The innermost visible container at `point`, ignoring `excluded` cells and everything inside them
    /// (a shape cannot be dropped into itself).
    func containerAt(_ point: CGPoint, excluding excluded: Set<String> = []) -> String? {
        for entry in entries.reversed() where !entry.isLocked && !entry.isEdge && entry.box.contains(point) {
            let id = entry.id
            guard let cell = model.cells[id], cell.kind == .vertex, Self.isContainer(cell.style), !excluded.contains(id) else { continue }
            var inside = false
            var ancestor = cell.parent
            var steps = 0
            while let current = ancestor, steps < 100_000 {
                if excluded.contains(current) { inside = true; break }
                ancestor = model.cells[current]?.parent
                steps += 1
            }
            if !inside { return id }
        }
        return nil
    }
}
