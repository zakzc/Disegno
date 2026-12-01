import Foundation

/// Layers are the children of the root cell; these commands add, rename, hide, lock, reorder and delete them.
enum LayerCommands {
    static func layers(in model: GraphModel) -> [String] { model.childOrder[model.rootID] ?? [] }

    static func name(of id: String, in model: GraphModel) -> String {
        if let cell = model.cells[id], let text = LabelRenderer.text(of: cell), !text.isEmpty { return text }
        let index = layers(in: model).firstIndex(of: id).map { $0 + 1 } ?? 1
        return "Layer \(index)"
    }

    /// The layer that holds `id`, however deep it sits.
    static func layer(of id: String, in model: GraphModel) -> String? {
        var current = model.cells[id]
        var steps = 0
        while let cell = current, steps < 100_000 {
            if cell.kind == .layer { return cell.id }
            current = cell.parent.flatMap { model.cells[$0] }
            steps += 1
        }
        return nil
    }

    static func add(
        named name: String, in model: GraphModel, makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> (operation: ModelOperation, id: String) {
        var id = makeID()
        while model.cells[id] != nil { id = DiagramFile.randomPageID() }
        let cell = Cell(id: id, parent: model.rootID, value: .text(name), kind: .layer)
        return (.add(cell), id)
    }

    static func rename(_ id: String, to name: String, in model: GraphModel) -> ModelOperation {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, model.cells[id]?.kind == .layer else { return .batch([]) }
        return EditCommands.setLabel(id, to: trimmed, in: model)
    }

    /// Removes a layer and everything on it. The last layer cannot be removed.
    static func delete(_ id: String, in model: GraphModel) -> ModelOperation {
        guard model.cells[id]?.kind == .layer, layers(in: model).count > 1 else { return .batch([]) }
        return .remove(id)
    }

    /// Moves a layer up (+1, in front) or down (−1) the stack.
    static func move(_ id: String, by step: Int, in model: GraphModel) -> ModelOperation {
        let order = layers(in: model)
        guard let index = order.firstIndex(of: id), order.indices.contains(index + step), step != 0 else { return .batch([]) }
        return .reorder(id, to: index + step)
    }

    static func setVisible(_ id: String, _ visible: Bool, in model: GraphModel) -> ModelOperation {
        guard let cell = model.cells[id], cell.kind == .layer, cell.visible != visible else { return .batch([]) }
        return .setVisible(id, visible)
    }

    static func setLocked(_ id: String, _ locked: Bool, in model: GraphModel) -> ModelOperation {
        guard let cell = model.cells[id], cell.kind == .layer, cell.style.flag("locked") != locked else { return .batch([]) }
        var style = cell.style
        style["locked"] = locked ? "1" : nil
        return .setStyle(id, style)
    }

    /// Moves the top-level cells of the selection onto `layer` (on top), keeping their positions.
    static func moveToLayer(_ ids: Set<String>, layer: String, in model: GraphModel) -> ModelOperation {
        guard model.cells[layer]?.kind == .layer else { return .batch([]) }
        let movable = EditCommands.topLevel(ids, in: model).sorted().filter { id in
            guard let parent = model.cells[id]?.parent else { return false }
            return model.cells[parent]?.kind == .layer && parent != layer
        }
        // Keep the z-order the cells had.
        let ordered = movable.sorted { a, b in
            let (pa, pb) = (model.cells[a]?.parent ?? "", model.cells[b]?.parent ?? "")
            let layersOrder = layers(in: model)
            if pa != pb { return (layersOrder.firstIndex(of: pa) ?? 0) < (layersOrder.firstIndex(of: pb) ?? 0) }
            return (model.childOrder[pa]?.firstIndex(of: a) ?? 0) < (model.childOrder[pa]?.firstIndex(of: b) ?? 0)
        }
        return .batch(ordered.map { .setParent($0, to: layer, at: nil) })
    }
}
