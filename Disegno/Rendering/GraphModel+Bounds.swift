import CoreGraphics

extension GraphModel {
    /// Cells nested deeper than this are treated as broken (a cycle or a hostile file).
    private static let maxDepth = 100_000

    /// Bounds of a vertex in page coordinates (parents' origins added, before rotation).
    /// `nil` for the root, layers, edges' children and cells without geometry.
    func absoluteBounds(of id: String) -> CGRect? {
        // Walk up to the layer, then compute from the top down (no recursion: files can nest deeply).
        var chain: [Cell] = []
        var current = cells[id]
        while let cell = current {
            guard cell.kind == .vertex || cell.kind == .other, cell.geometry != nil,
                  let parentID = cell.parent, let parent = cells[parentID],
                  chain.count < Self.maxDepth else { return nil }
            chain.append(cell)
            switch parent.kind {
            case .root, .layer: current = nil
            case .edge: return nil
            case .vertex, .other: current = parent
            }
        }

        var parentBounds: CGRect?
        for cell in chain.reversed() {
            guard let geometry = cell.geometry else { return nil }
            var rect = CGRect(x: geometry.x, y: geometry.y, width: geometry.width, height: geometry.height)
            if let parentBounds {
                if geometry.relative {
                    rect.origin = CGPoint(
                        x: parentBounds.minX + geometry.x * parentBounds.width + (geometry.offset?.x ?? 0),
                        y: parentBounds.minY + geometry.y * parentBounds.height + (geometry.offset?.y ?? 0)
                    )
                } else {
                    rect.origin = CGPoint(x: parentBounds.minX + geometry.x, y: parentBounds.minY + geometry.y)
                }
            }
            parentBounds = rect
        }
        return parentBounds
    }

    /// A cell is drawn only if it, its layer and all its ancestors are visible
    /// and no ancestor is collapsed.
    func isVisible(_ id: String) -> Bool {
        guard let cell = cells[id], cell.visible else { return false }
        var current = cell
        var steps = 0
        while let parentID = current.parent, let parent = cells[parentID], steps < Self.maxDepth {
            if !parent.visible { return false }
            if parent.collapsed && (parent.kind == .vertex || parent.kind == .other) { return false }
            current = parent
            steps += 1
        }
        return true
    }

    /// A locked cell, or any cell inside a locked layer or group, can be seen but not selected or edited.
    func isLocked(_ id: String) -> Bool {
        var current = cells[id]
        var steps = 0
        while let cell = current, steps < Self.maxDepth {
            if cell.style.flag("locked") { return true }
            current = cell.parent.flatMap { cells[$0] }
            steps += 1
        }
        return false
    }

    /// Ids of all drawable cells, back to front: layers in order, each cell before its children.
    func drawOrder() -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        var stack = Array((childOrder[rootID] ?? []).reversed())
        while let id = stack.popLast() {
            guard let cell = cells[id], seen.insert(id).inserted else { continue }
            if cell.kind != .layer { result.append(id) }
            stack.append(contentsOf: (childOrder[id] ?? []).reversed())
        }
        return result
    }
}

extension GraphModel {
    /// The area covered by the top-level cells (shapes and the loose ends of edges); `nil` if there are none.
    func topLevelBounds() -> CGRect? {
        var result = CGRect.null
        for layer in childOrder[rootID] ?? [] {
            for id in childOrder[layer] ?? [] {
                guard let cell = cells[id] else { continue }
                if cell.kind == .edge {
                    guard let geometry = cell.geometry else { continue }
                    var points = geometry.points
                    if cell.source == nil, let point = geometry.sourcePoint { points.append(point) }
                    if cell.target == nil, let point = geometry.targetPoint { points.append(point) }
                    for point in points { result = result.union(CGRect(origin: point, size: .zero)) }
                } else if let bounds = absoluteBounds(of: id) {
                    result = result.union(bounds)
                }
            }
        }
        return result.isNull ? nil : result
    }
}
