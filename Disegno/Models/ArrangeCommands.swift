import CoreGraphics
import Foundation

enum AlignEdge: CaseIterable {
    case left, center, right, top, middle, bottom
}

enum DistributeAxis {
    case horizontal, vertical
}

/// Position, alignment, grouping and ordering of cells, as model operations (the Arrange menu and tab).
enum ArrangeCommands {
    // MARK: Align and distribute

    private static func shapes(_ ids: Set<String>, in model: GraphModel) -> [(id: String, bounds: CGRect)] {
        EditCommands.topLevel(ids, in: model).sorted().compactMap { id in
            guard model.cells[id]?.kind == .vertex, let bounds = model.absoluteBounds(of: id) else { return nil }
            return (id, bounds)
        }
    }

    static func align(_ ids: Set<String>, _ edge: AlignEdge, in model: GraphModel) -> ModelOperation {
        let items = shapes(ids, in: model)
        guard items.count > 1 else { return .batch([]) }
        let union = items.reduce(CGRect.null) { $0.union($1.bounds) }
        let moves = items.map { item -> ModelOperation in
            let b = item.bounds
            let delta: CGSize
            switch edge {
            case .left: delta = CGSize(width: union.minX - b.minX, height: 0)
            case .right: delta = CGSize(width: union.maxX - b.maxX, height: 0)
            case .center: delta = CGSize(width: union.midX - b.midX, height: 0)
            case .top: delta = CGSize(width: 0, height: union.minY - b.minY)
            case .bottom: delta = CGSize(width: 0, height: union.maxY - b.maxY)
            case .middle: delta = CGSize(width: 0, height: union.midY - b.midY)
            }
            return EditCommands.move([item.id], by: delta, in: model)
        }
        return .batch(moves)
    }

    /// Spreads three or more shapes so the gaps between neighbours are equal; the outer two stay put.
    static func distribute(_ ids: Set<String>, _ axis: DistributeAxis, in model: GraphModel) -> ModelOperation {
        var items = shapes(ids, in: model)
        guard items.count > 2 else { return .batch([]) }
        let horizontal = axis == .horizontal
        items.sort { horizontal ? $0.bounds.minX < $1.bounds.minX : $0.bounds.minY < $1.bounds.minY }
        func start(_ r: CGRect) -> CGFloat { horizontal ? r.minX : r.minY }
        func end(_ r: CGRect) -> CGFloat { horizontal ? r.maxX : r.maxY }
        func length(_ r: CGRect) -> CGFloat { end(r) - start(r) }
        let span = end(items.map(\.bounds).max { end($0) < end($1) } ?? .zero) - start(items[0].bounds)
        let gap = (span - items.reduce(0) { $0 + length($1.bounds) }) / CGFloat(items.count - 1)
        var cursor = start(items[0].bounds)
        var moves: [ModelOperation] = []
        for item in items {
            let shift = cursor - start(item.bounds)
            moves.append(EditCommands.move([item.id], by: horizontal ? CGSize(width: shift, height: 0) : CGSize(width: 0, height: shift), in: model))
            cursor += length(item.bounds) + gap
        }
        return .batch(moves)
    }

    // MARK: Frame, rotation, flip

    /// New position and size in page coordinates; `nil` keeps that value.
    static func setFrame(_ id: String, x: Double?, y: Double?, width: Double?, height: Double?, in model: GraphModel) -> ModelOperation {
        guard let bounds = model.absoluteBounds(of: id) else { return .batch([]) }
        let rect = CGRect(
            x: x ?? bounds.minX, y: y ?? bounds.minY,
            width: max(1, width ?? bounds.width), height: max(1, height ?? bounds.height)
        )
        return rect == bounds ? .batch([]) : EditCommands.resize(id, to: rect, in: model)
    }

    static func setRotation(_ degrees: Double, for ids: Set<String>, in model: GraphModel) -> ModelOperation {
        let value = degrees.truncatingRemainder(dividingBy: 360)
        let text = value == 0 ? nil : (value == value.rounded() ? String(Int(value)) : String(value))
        return FormatCommands.set("rotation", to: text, for: ids, in: model)
    }

    static func flip(_ ids: Set<String>, horizontal: Bool, in model: GraphModel) -> ModelOperation {
        let key = horizontal ? "flipH" : "flipV"
        var operations: [ModelOperation] = []
        for id in ids.sorted() {
            guard let cell = model.cells[id], cell.kind == .vertex else { continue }
            operations.append(FormatCommands.set(key, to: cell.style.flag(key) ? nil : "1", for: [id], in: model))
        }
        return .batch(operations)
    }

    // MARK: Order by one step

    static func bringForward(_ ids: Set<String>, in model: GraphModel) -> ModelOperation { step(ids, forward: true, in: model) }
    static func sendBackward(_ ids: Set<String>, in model: GraphModel) -> ModelOperation { step(ids, forward: false, in: model) }

    private static func step(_ ids: Set<String>, forward: Bool, in model: GraphModel) -> ModelOperation {
        var byParent: [String: Set<String>] = [:]
        for id in ids {
            guard let cell = model.cells[id], cell.kind != .root, cell.kind != .layer, let parent = cell.parent else { continue }
            byParent[parent, default: []].insert(id)
        }
        var operations: [ModelOperation] = []
        for (parent, selected) in byParent.sorted(by: { $0.key < $1.key }) {
            var order = model.childOrder[parent] ?? []
            let indices = order.indices.filter { selected.contains(order[$0]) }
            for index in forward ? indices.reversed() : indices {
                let next = forward ? index + 1 : index - 1
                guard order.indices.contains(next), !selected.contains(order[next]) else { continue }
                order.swapAt(index, next)
                operations.append(.reorder(order[next], to: next))
            }
        }
        return .batch(operations)
    }

    // MARK: Group, ungroup

    struct GroupResult {
        var operation: ModelOperation
        var groupID: String
    }

    struct UngroupResult {
        var operation: ModelOperation
        var children: [String]
    }

    private static func origin(of id: String?, in model: GraphModel) -> CGPoint {
        guard let id, model.cells[id]?.kind != .layer, let bounds = model.absoluteBounds(of: id) else { return .zero }
        return bounds.origin
    }

    private static func shifted(_ geometry: Geometry, by delta: CGPoint, isEdge: Bool) -> Geometry {
        var result = geometry
        if isEdge {
            result.points = geometry.points.map { CGPoint(x: $0.x + delta.x, y: $0.y + delta.y) }
            result.sourcePoint = geometry.sourcePoint.map { CGPoint(x: $0.x + delta.x, y: $0.y + delta.y) }
            result.targetPoint = geometry.targetPoint.map { CGPoint(x: $0.x + delta.x, y: $0.y + delta.y) }
        } else if !geometry.relative {
            result.x += delta.x
            result.y += delta.y
        }
        return result
    }

    /// Puts two or more cells that share a parent into a new group shape; each keeps its place on the page.
    static func group(
        _ ids: Set<String>, in model: GraphModel, makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> GroupResult? {
        let members = EditCommands.topLevel(ids, in: model).filter { model.cells[$0]?.kind == .vertex || model.cells[$0]?.kind == .edge }
        guard members.count > 1, let parent = model.cells[members[0]]?.parent,
              members.allSatisfy({ model.cells[$0]?.parent == parent }) else { return nil }

        let parentOrigin = origin(of: parent, in: model)
        var box = CGRect.null
        for id in members {
            guard let cell = model.cells[id] else { continue }
            if cell.kind == .vertex, let bounds = model.absoluteBounds(of: id) {
                box = box.union(bounds)
            } else if let geometry = cell.geometry {
                for point in geometry.points + [geometry.sourcePoint, geometry.targetPoint].compactMap({ $0 }) {
                    box = box.union(CGRect(x: point.x + parentOrigin.x, y: point.y + parentOrigin.y, width: 0, height: 0))
                }
            }
        }
        guard !box.isNull else { return nil }

        var groupID = makeID()
        while model.cells[groupID] != nil { groupID = DiagramFile.randomPageID() }
        let local = CGRect(x: box.minX - parentOrigin.x, y: box.minY - parentOrigin.y, width: box.width, height: box.height)
        var group = Cell(id: groupID, parent: parent, kind: .vertex)
        group.style = Style("group;")
        group.connectable = false
        group.geometry = Geometry(x: local.minX, y: local.minY, width: max(1, local.width), height: max(1, local.height))

        let siblings = model.childOrder[parent] ?? []
        let inOrder = members.sorted { (siblings.firstIndex(of: $0) ?? 0) < (siblings.firstIndex(of: $1) ?? 0) }
        let top = inOrder.compactMap { siblings.firstIndex(of: $0) }.max() ?? siblings.count - 1
        var operations: [ModelOperation] = [.add(group, at: top + 1)]
        for id in inOrder {
            guard let cell = model.cells[id], let geometry = cell.geometry else { continue }
            operations.append(.setGeometry(id, shifted(geometry, by: CGPoint(x: -local.minX, y: -local.minY), isEdge: cell.kind == .edge)))
            operations.append(.setParent(id, to: groupID, at: nil))
        }
        return GroupResult(operation: .batch(operations), groupID: groupID)
    }

    /// Dissolves the selected groups (or containers): their children move up to the group's parent.
    static func ungroup(_ ids: Set<String>, in model: GraphModel) -> UngroupResult? {
        let groups = EditCommands.topLevel(ids, in: model).sorted().filter { id in
            model.cells[id]?.kind == .vertex && !(model.childOrder[id] ?? []).isEmpty
        }
        guard !groups.isEmpty else { return nil }
        var operations: [ModelOperation] = []
        var children: [String] = []
        for groupID in groups {
            guard let group = model.cells[groupID], let parent = group.parent, let geometry = group.geometry else { continue }
            let siblings = model.childOrder[parent] ?? []
            let index = siblings.firstIndex(of: groupID) ?? siblings.count
            let delta = CGPoint(x: geometry.x, y: geometry.y)
            for (offset, id) in (model.childOrder[groupID] ?? []).enumerated() {
                guard let cell = model.cells[id] else { continue }
                if let childGeometry = cell.geometry {
                    operations.append(.setGeometry(id, shifted(childGeometry, by: delta, isEdge: cell.kind == .edge)))
                }
                operations.append(.setParent(id, to: parent, at: index + offset))
                children.append(id)
            }
            let center = CGPoint(x: geometry.x + geometry.width / 2, y: geometry.y + geometry.height / 2)
            for (edgeID, edge) in model.cells.sorted(by: { $0.key < $1.key }) where edge.kind == .edge && (edge.source == groupID || edge.target == groupID) {
                var edgeGeometry = edge.geometry ?? Geometry(relative: true)
                if edge.source == groupID { edgeGeometry.sourcePoint = center }
                if edge.target == groupID { edgeGeometry.targetPoint = center }
                operations.append(.setGeometry(edgeID, edgeGeometry))
                operations.append(.setTerminals(edgeID, source: edge.source == groupID ? nil : edge.source, target: edge.target == groupID ? nil : edge.target))
            }
            operations.append(.remove(groupID))
        }
        return UngroupResult(operation: .batch(operations), children: children)
    }

    /// Moves cells out of the shape or group they sit in, up to its parent, without moving them on the page.
    static func removeFromGroup(_ ids: Set<String>, in model: GraphModel) -> ModelOperation {
        var operations: [ModelOperation] = []
        for id in EditCommands.topLevel(ids, in: model).sorted() {
            guard let cell = model.cells[id], let parentID = cell.parent, let parent = model.cells[parentID],
                  parent.kind == .vertex, let grandparent = parent.parent, let parentGeometry = parent.geometry else { continue }
            if let geometry = cell.geometry {
                operations.append(.setGeometry(id, shifted(geometry, by: CGPoint(x: parentGeometry.x, y: parentGeometry.y), isEdge: cell.kind == .edge)))
            }
            let position = (model.childOrder[grandparent]?.firstIndex(of: parentID)).map { $0 + 1 }
            operations.append(.setParent(id, to: grandparent, at: position))
        }
        return .batch(operations)
    }

    /// Folds or unfolds containers (shapes that hold other cells).
    static func toggleCollapsed(_ ids: Set<String>, in model: GraphModel) -> ModelOperation {
        .batch(ids.sorted().compactMap { id in
            guard let cell = model.cells[id], cell.kind == .vertex, !(model.childOrder[id] ?? []).isEmpty else { return nil }
            return .setCollapsed(id, !cell.collapsed)
        })
    }
}
