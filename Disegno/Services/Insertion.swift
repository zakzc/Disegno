import CoreGraphics
import Foundation

/// Puts a library item into a diagram. It is a paste at a point: new ids, one undo step,
/// the new cells selected, and a frame sent behind what it will hold.
enum Insertion {
    struct Result {
        var operation: ModelOperation
        /// The new top-level cells.
        var selection: [String]
        /// The cell whose label should open for editing right away; `nil` for plain edges.
        var editTarget: String?
    }

    /// Centers the item on `point` (snapped to `gridSize`), inside `parent` (a container) or on the first layer.
    static func insert(
        _ item: LibraryItem, at point: CGPoint, into model: GraphModel, parent: String?, gridSize: CGFloat?,
        defaultVertexStyle: String? = nil, defaultEdgeStyle: String? = nil,
        makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> Result? {
        guard let target = parent ?? model.childOrder[model.rootID]?.first, model.cells[target] != nil,
              let snippet = try? DrawioReader.read(Data(item.xml.utf8)).file.pages.first?.model,
              let bounds = snippet.topLevelBounds() else { return nil }

        var origin = CGPoint(x: point.x - bounds.width / 2, y: point.y - bounds.height / 2)
        if let gridSize {
            origin = CGPoint(x: Snapping.snapToGrid(origin.x, size: gridSize), y: Snapping.snapToGrid(origin.y, size: gridSize))
        }
        let offset = CGSize(width: origin.x - bounds.minX, height: origin.y - bounds.minY)
        guard var result = Clipboard.paste(item.xml, into: model, parent: target, offset: offset, makeID: makeID) else { return nil }

        var after = model
        guard (try? after.apply(result.operation)) != nil else { return nil }
        if item.insertsBehind {
            let back = EditCommands.sendToBack(Set(result.selection), in: after)
            result.operation = .batch([result.operation, back])
            _ = try? after.apply(back)
        }

        // A plain shape or edge takes on the diagram's default look; presets keep their own.
        if item.kind != .preset, result.selection.count == 1, let id = result.selection.first, let cell = after.cells[id] {
            let defaults = cell.kind == .edge ? defaultEdgeStyle : defaultVertexStyle
            let merged = DefaultStyles.merged(cell.style, with: defaults)
            if merged != cell.style {
                result.operation = .batch([result.operation, .setStyle(id, merged)])
                _ = try? after.apply(.setStyle(id, merged))
            }
        }

        let editTarget = result.selection.first { id in
            guard let cell = after.cells[id] else { return false }
            return LabelRenderer.text(of: cell) != nil
        } ?? result.selection.first { after.cells[$0]?.kind == .vertex }
        return Result(operation: result.operation, selection: result.selection, editTarget: editTarget)
    }
}
