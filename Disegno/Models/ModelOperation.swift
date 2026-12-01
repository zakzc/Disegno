import Foundation

enum ModelError: Error, Equatable {
    case unknownCell(String)
    case duplicateID(String)
    case cannotRemoveRoot
    case cannotMoveRoot
    /// A cell cannot be moved into itself or one of its own descendants.
    case cycle
    case invalidIndex(Int)
    case unknownPage(String)
}

/// A change to a page's cells. Applying one returns the operation that undoes it, so undo and redo
/// are the same machinery as editing.
indirect enum ModelOperation: Equatable, Sendable {
    /// Adds a cell to `cell.parent`; `at` is its z-order position (`nil` = on top).
    case add(Cell, at: Int? = nil)
    /// Removes a cell and everything inside it. Edges that point to it are left alone.
    case remove(String)
    case setGeometry(String, Geometry?)
    case setStyle(String, Style)
    case setValue(String, CellValue)
    case setParent(String, to: String, at: Int?)
    case setTerminals(String, source: String?, target: String?)
    case setVisible(String, Bool)
    case setCollapsed(String, Bool)
    /// Moves a cell to a position among its siblings (0 = back).
    case reorder(String, to: Int)
    /// Several operations that succeed or fail together and undo as one step.
    case batch([ModelOperation])
}

extension GraphModel {
    /// Applies `operation` and returns its inverse. If it throws, the model is unchanged.
    @discardableResult
    mutating func apply(_ operation: ModelOperation) throws -> ModelOperation {
        switch operation {
        case .add(let cell, let index):
            return try add(cell, at: index)
        case .remove(let id):
            return try remove(id)
        case .setGeometry(let id, let geometry):
            let old = try cell(id).geometry
            cells[id]?.geometry = geometry
            return .setGeometry(id, old)
        case .setStyle(let id, let style):
            let old = try cell(id).style
            cells[id]?.style = style
            return .setStyle(id, old)
        case .setValue(let id, let value):
            let old = try cell(id).value
            cells[id]?.value = value
            return .setValue(id, old)
        case .setTerminals(let id, let source, let target):
            let old = try cell(id)
            for terminal in [source, target].compactMap({ $0 }) { _ = try cell(terminal) }
            cells[id]?.source = source
            cells[id]?.target = target
            return .setTerminals(id, source: old.source, target: old.target)
        case .setVisible(let id, let visible):
            let old = try cell(id).visible
            cells[id]?.visible = visible
            return .setVisible(id, old)
        case .setCollapsed(let id, let collapsed):
            let old = try cell(id).collapsed
            cells[id]?.collapsed = collapsed
            return .setCollapsed(id, old)
        case .setParent(let id, let parent, let index):
            return try move(id, to: parent, at: index)
        case .reorder(let id, let index):
            return try reorder(id, to: index)
        case .batch(let operations):
            let original = self
            var inverses: [ModelOperation] = []
            do {
                for operation in operations { inverses.append(try apply(operation)) }
            } catch {
                self = original
                throw error
            }
            return .batch(inverses.reversed())
        }
    }

    // MARK: Private

    private func cell(_ id: String) throws -> Cell {
        guard let cell = cells[id] else { throw ModelError.unknownCell(id) }
        return cell
    }

    private mutating func add(_ cell: Cell, at index: Int?) throws -> ModelOperation {
        guard cells[cell.id] == nil else { throw ModelError.duplicateID(cell.id) }
        guard let parent = cell.parent, cells[parent] != nil else { throw ModelError.unknownCell(cell.parent ?? "") }
        var siblings = childOrder[parent] ?? []
        let position = index ?? siblings.count
        guard (0...siblings.count).contains(position) else { throw ModelError.invalidIndex(position) }
        siblings.insert(cell.id, at: position)
        cells[cell.id] = cell
        childOrder[parent] = siblings
        return .remove(cell.id)
    }

    private mutating func remove(_ id: String) throws -> ModelOperation {
        guard id != rootID else { throw ModelError.cannotRemoveRoot }
        let target = try cell(id)

        // The cell and its descendants, parents first, each with its place among its siblings.
        var restore: [ModelOperation] = []
        var stack = [id]
        while let current = stack.popLast() {
            guard let cell = cells[current], let parent = cell.parent else { continue }
            restore.append(.add(cell, at: childOrder[parent]?.firstIndex(of: current)))
            stack.append(contentsOf: (childOrder[current] ?? []).reversed())
        }
        for case .add(let removed, _) in restore {
            cells[removed.id] = nil
            childOrder[removed.id] = nil
        }
        if let parent = target.parent {
            childOrder[parent]?.removeAll { $0 == id }
        }
        return .batch(restore)
    }

    private mutating func move(_ id: String, to newParent: String, at index: Int?) throws -> ModelOperation {
        guard id != rootID else { throw ModelError.cannotMoveRoot }
        let moving = try cell(id)
        _ = try cell(newParent)
        // Walk up from the new parent: meeting `id` means the new parent is inside the moving cell.
        var ancestor: String? = newParent
        var steps = 0
        while let current = ancestor, steps < 100_000 {
            if current == id { throw ModelError.cycle }
            ancestor = cells[current]?.parent
            steps += 1
        }
        guard let oldParent = moving.parent, let oldIndex = childOrder[oldParent]?.firstIndex(of: id) else {
            throw ModelError.unknownCell(id)
        }
        var targetSiblings = oldParent == newParent ? (childOrder[oldParent] ?? []).filter { $0 != id } : (childOrder[newParent] ?? [])
        let position = index ?? targetSiblings.count
        guard (0...targetSiblings.count).contains(position) else { throw ModelError.invalidIndex(position) }

        childOrder[oldParent]?.removeAll { $0 == id }
        targetSiblings.insert(id, at: position)
        childOrder[newParent] = targetSiblings
        cells[id]?.parent = newParent
        return .setParent(id, to: oldParent, at: oldIndex)
    }

    private mutating func reorder(_ id: String, to index: Int) throws -> ModelOperation {
        guard let parent = try cell(id).parent, var siblings = childOrder[parent],
              let old = siblings.firstIndex(of: id) else { throw ModelError.unknownCell(id) }
        guard siblings.indices.contains(index) else { throw ModelError.invalidIndex(index) }
        siblings.remove(at: old)
        siblings.insert(id, at: index)
        childOrder[parent] = siblings
        return .reorder(id, to: old)
    }
}
