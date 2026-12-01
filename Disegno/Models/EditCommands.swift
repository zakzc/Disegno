import CoreGraphics

/// Turns user intentions (move, resize, delete, relabel) into model operations. Pure functions of the
/// model, so they are easy to test and the undo step is exactly what they return.
enum EditCommands {
    // MARK: Move

    /// Moves the selected cells. A cell inside a selected group moves with the group, so it is not shifted again.
    /// Connected edge ends are not touched: they follow their shapes when the edge is drawn.
    static func move(_ ids: Set<String>, by delta: CGSize, in model: GraphModel) -> ModelOperation {
        guard delta != .zero else { return .batch([]) }
        var operations: [ModelOperation] = []
        for id in topLevel(ids, in: model).sorted() {
            guard let cell = model.cells[id], var geometry = cell.geometry else { continue }
            switch cell.kind {
            case .vertex, .other:
                guard !geometry.relative else { continue }
                geometry.x += delta.width
                geometry.y += delta.height
            case .edge:
                geometry.points = geometry.points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
                if cell.source == nil || model.cells[cell.source ?? ""] == nil {
                    geometry.sourcePoint = geometry.sourcePoint.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
                }
                if cell.target == nil || model.cells[cell.target ?? ""] == nil {
                    geometry.targetPoint = geometry.targetPoint.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
                }
            case .root, .layer:
                continue
            }
            operations.append(.setGeometry(id, geometry))
        }
        return .batch(operations)
    }

    // MARK: Resize

    /// Gives a shape new bounds in page coordinates (stored relative to its parent), at least 1 × 1.
    static func resize(_ id: String, to bounds: CGRect, in model: GraphModel) -> ModelOperation {
        guard let cell = model.cells[id], var geometry = cell.geometry, !geometry.relative,
              cell.kind == .vertex || cell.kind == .other else { return .batch([]) }
        let origin = parentOrigin(of: cell, in: model)
        let rect = bounds.standardized
        geometry.x = rect.minX - origin.x
        geometry.y = rect.minY - origin.y
        geometry.width = max(1, rect.width)
        geometry.height = max(1, rect.height)
        return .setGeometry(id, geometry)
    }

    // MARK: Delete

    /// Deletes shapes and edges as draw.io does: connected edges stay as loose edges at their old
    /// position (⌫), or go too with `withConnectedEdges` (⌘⌫). `endpoints` gives an edge's current
    /// start and end in page coordinates, so a loose end stays where it was drawn.
    static func delete(
        _ ids: Set<String>, withConnectedEdges: Bool, in model: GraphModel,
        endpoints: (String) -> (CGPoint, CGPoint)?
    ) -> ModelOperation {
        let deletable = ids.filter { id in
            guard let kind = model.cells[id]?.kind else { return false }
            return kind != .root && kind != .layer
        }
        let roots = topLevel(Set(deletable), in: model)
        guard !roots.isEmpty else { return .batch([]) }

        var removed: Set<String> = []
        for root in roots { removed.formUnion(subtree(of: root, in: model)) }

        var operations: [ModelOperation] = []
        var extraRemovals: [String] = []
        for (id, cell) in model.cells.sorted(by: { $0.key < $1.key }) where cell.kind == .edge && !removed.contains(id) {
            let sourceGone = cell.source.map(removed.contains) ?? false
            let targetGone = cell.target.map(removed.contains) ?? false
            guard sourceGone || targetGone else { continue }
            if withConnectedEdges {
                extraRemovals.append(id)
                continue
            }
            var geometry = cell.geometry ?? Geometry(relative: true)
            let origin = parentOrigin(of: cell, in: model)
            if let (start, end) = endpoints(id) {
                if sourceGone { geometry.sourcePoint = CGPoint(x: start.x - origin.x, y: start.y - origin.y) }
                if targetGone { geometry.targetPoint = CGPoint(x: end.x - origin.x, y: end.y - origin.y) }
            }
            operations.append(.setGeometry(id, geometry))
            operations.append(.setTerminals(id, source: sourceGone ? nil : cell.source, target: targetGone ? nil : cell.target))
        }

        let removalRoots = topLevel(Set(roots).union(extraRemovals), in: model)
        operations.append(contentsOf: removalRoots.sorted().map { .remove($0) })
        return .batch(operations)
    }

    // MARK: Label

    static func setLabel(_ id: String, to text: String, in model: GraphModel) -> ModelOperation {
        guard let cell = model.cells[id] else { return .batch([]) }
        switch cell.value {
        case .text:
            return .setValue(id, .text(text))
        case .object(let tag, _, let attributes):
            return .setValue(id, .object(tag: tag, label: text, attributes: attributes))
        }
    }

    // MARK: Helpers

    /// The ids that have no ancestor in the set: moving or removing these covers everything else.
    static func topLevel(_ ids: Set<String>, in model: GraphModel) -> [String] {
        ids.filter { id in
            guard let cell = model.cells[id], cell.kind != .root, cell.kind != .layer else { return false }
            var ancestor = cell.parent
            var steps = 0
            while let current = ancestor, steps < 100_000 {
                if ids.contains(current) { return false }
                ancestor = model.cells[current]?.parent
                steps += 1
            }
            return true
        }
    }

    static func subtree(of id: String, in model: GraphModel) -> Set<String> {
        var result: Set<String> = []
        var stack = [id]
        while let current = stack.popLast() {
            guard result.insert(current).inserted else { continue }
            stack.append(contentsOf: model.childOrder[current] ?? [])
        }
        return result
    }

    private static func parentOrigin(of cell: Cell, in model: GraphModel) -> CGPoint {
        guard let parent = cell.parent, let bounds = model.absoluteBounds(of: parent) else { return .zero }
        return bounds.origin
    }
}

extension EditCommands {
    /// Brings cells to the front of their siblings, keeping their order among themselves.
    static func bringToFront(_ ids: Set<String>, in model: GraphModel) -> ModelOperation {
        reordered(ids, in: model, toFront: true)
    }

    static func sendToBack(_ ids: Set<String>, in model: GraphModel) -> ModelOperation {
        reordered(ids, in: model, toFront: false)
    }

    private static func reordered(_ ids: Set<String>, in model: GraphModel, toFront: Bool) -> ModelOperation {
        var operations: [ModelOperation] = []
        var byParent: [String: [String]] = [:]
        for id in ids {
            guard let cell = model.cells[id], cell.kind != .root, cell.kind != .layer, let parent = cell.parent else { continue }
            byParent[parent, default: []].append(id)
        }
        for (parent, selected) in byParent.sorted(by: { $0.key < $1.key }) {
            let siblings = model.childOrder[parent] ?? []
            let inOrder = siblings.filter { selected.contains($0) }
            let desired = toFront ? siblings.filter { !selected.contains($0) } + inOrder : inOrder + siblings.filter { !selected.contains($0) }
            guard desired != siblings else { continue }
            // Move one cell at a time, simulating the list so every index is right when it is applied.
            var current = siblings
            for id in toFront ? inOrder : inOrder.reversed() {
                let target = toFront ? current.count - 1 : 0
                guard let from = current.firstIndex(of: id), from != target else { continue }
                current.remove(at: from)
                current.insert(id, at: target)
                operations.append(.reorder(id, to: target))
            }
        }
        return .batch(operations)
    }
}
