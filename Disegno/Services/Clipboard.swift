import AppKit
import CoreGraphics
import Foundation

/// Copy, paste and duplicate. The pasteboard holds plain draw.io XML (`<mxGraphModel>`), so it also
/// pastes into draw.io, and anything copied from draw.io pastes here.
enum Clipboard {
    struct PasteResult {
        var operation: ModelOperation
        /// The new top-level cells, back to front: what the user should find selected afterwards.
        var selection: [String]
    }

    // MARK: Copy

    /// The selection, everything inside it, and the edges that join two copied cells, as draw.io XML.
    /// Edges to cells that are not copied become loose; `endpoints` keeps their ends where they were.
    static func xml(
        for ids: Set<String>, in model: GraphModel, endpoints: ((String) -> (CGPoint, CGPoint)?)? = nil
    ) -> String? {
        let roots = EditCommands.topLevel(ids, in: model)
        guard !roots.isEmpty else { return nil }
        var included: Set<String> = []
        for root in roots { included.formUnion(EditCommands.subtree(of: root, in: model)) }
        for (id, cell) in model.cells where cell.kind == .edge && !included.contains(id) {
            if let source = cell.source, let target = cell.target, included.contains(source), included.contains(target) {
                included.insert(id)
            }
        }

        var cells: [String: Cell] = [
            "0": Cell(id: "0", parent: nil, kind: .root),
            "1": Cell(id: "1", parent: "0", kind: .layer),
        ]
        var order: [String: [String]] = ["0": ["1"], "1": []]
        for id in model.drawOrder() where included.contains(id) {
            guard var cell = model.cells[id] else { continue }
            let keepsParent = cell.parent.map(included.contains) ?? false
            if !keepsParent {
                let origin = cell.parent.flatMap { model.absoluteBounds(of: $0)?.origin } ?? .zero
                cell.geometry = cell.geometry.map { shifted($0, by: origin, isEdge: cell.kind == .edge) }
                cell.parent = "1"
            }
            if cell.kind == .edge {
                let sourceKept = cell.source.map(included.contains) ?? false
                let targetKept = cell.target.map(included.contains) ?? false
                if !sourceKept || !targetKept, let (start, end) = endpoints?(id), keepsParent == false {
                    var geometry = cell.geometry ?? Geometry(relative: true)
                    if !sourceKept { geometry.sourcePoint = start }
                    if !targetKept { geometry.targetPoint = end }
                    cell.geometry = geometry
                }
                if !sourceKept { cell.source = nil }
                if !targetKept { cell.target = nil }
            }
            cells[id] = cell
            order[cell.parent ?? "1", default: []].append(id)
        }

        let page = DiagramPage(id: "clipboard", name: "clipboard", model: GraphModel(cells: cells, rootID: "0", childOrder: order))
        guard let data = try? DrawioWriter.write(DiagramFile(pages: [page]), compressed: false),
              let text = String(data: data, encoding: .utf8),
              let start = text.range(of: "<mxGraphModel"), let end = text.range(of: "</mxGraphModel>") else { return nil }
        return String(text[start.lowerBound..<end.upperBound])
    }

    // MARK: Paste

    /// Turns clipboard XML into one undoable operation: every cell gets a new id, edges are reconnected
    /// inside the pasted set only, and the top-level cells are moved by `offset`.
    /// `nil` when there is nothing usable to paste.
    static func paste(
        _ xml: String, into model: GraphModel, parent: String, offset: CGSize,
        makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> PasteResult? {
        guard model.cells[parent] != nil, xml.contains("<mxGraphModel") || xml.contains("<mxfile"),
              let read = try? DrawioReader.read(Data(xml.utf8)), let clip = read.file.pages.first?.model else { return nil }

        let layers = Set(clip.childOrder[clip.rootID] ?? [])
        let order = clip.drawOrder()
        guard !order.isEmpty else { return nil }

        var newIDs: [String: String] = [:]
        var used = Set(model.cells.keys)
        for id in order {
            var candidate = makeID()
            while used.contains(candidate) { candidate = makeID() }
            used.insert(candidate)
            newIDs[id] = candidate
        }

        // Pasting into a container: positions are page positions, so make them relative to the container.
        let containerOrigin = model.cells[parent]?.kind == .layer ? .zero : (model.absoluteBounds(of: parent)?.origin ?? .zero)
        let shift = CGPoint(x: offset.width - containerOrigin.x, y: offset.height - containerOrigin.y)

        var operations: [ModelOperation] = []
        var selection: [String] = []
        for id in order {
            guard var cell = clip.cells[id], let newID = newIDs[id] else { continue }
            let isTop = cell.parent.map(layers.contains) ?? false
            cell.id = newID
            cell.parent = isTop ? parent : cell.parent.flatMap { newIDs[$0] }
            cell.source = cell.source.flatMap { newIDs[$0] }
            cell.target = cell.target.flatMap { newIDs[$0] }
            if isTop {
                cell.geometry = cell.geometry.map { shifted($0, by: shift, isEdge: cell.kind == .edge) }
                selection.append(newID)
            }
            operations.append(.add(cell))
        }
        guard !operations.isEmpty else { return nil }
        return PasteResult(operation: .batch(operations), selection: selection)
    }

    /// Copies the selection in place, offset, into the parent of its first cell.
    static func duplicate(
        _ ids: Set<String>, in model: GraphModel, offset: CGSize,
        endpoints: ((String) -> (CGPoint, CGPoint)?)? = nil, makeID: () -> String = { DiagramFile.randomPageID() }
    ) -> PasteResult? {
        let roots = EditCommands.topLevel(ids, in: model)
        let firstRoot = model.drawOrder().first { roots.contains($0) }
        guard let firstRoot, let parent = model.cells[firstRoot]?.parent,
              let text = xml(for: ids, in: model, endpoints: endpoints) else { return nil }
        return paste(text, into: model, parent: parent, offset: offset, makeID: makeID)
    }

    // MARK: Images

    /// An image cell for picture data from another app. Drawn at most `maxSide` points on its longer side.
    static func imageCell(
        from data: Data, mimeType: String, id: String, parent: String, center: CGPoint, maxSide: CGFloat = 300
    ) -> Cell? {
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let width = (image.size.width * scale).rounded(), height = (image.size.height * scale).rounded()
        var style = Style(baseName: nil, entries: [])
        style["shape"] = "image"
        style["verticalLabelPosition"] = "bottom"
        style["verticalAlign"] = "top"
        style["imageAspect"] = "0"
        style["aspect"] = "fixed"
        // draw.io writes embedded images without ";base64", because ";" separates style entries.
        style["image"] = "data:\(mimeType),\(data.base64EncodedString())"
        return Cell(
            id: id, parent: parent, kind: .vertex,
            geometry: Geometry(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        ).with(style: style)
    }

    // MARK: Helpers

    private static func shifted(_ geometry: Geometry, by delta: CGPoint, isEdge: Bool) -> Geometry {
        var result = geometry
        if isEdge {
            func move(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + delta.x, y: point.y + delta.y) }
            result.points = geometry.points.map(move)
            result.sourcePoint = geometry.sourcePoint.map(move)
            result.targetPoint = geometry.targetPoint.map(move)
        } else if !geometry.relative {
            result.x += delta.x
            result.y += delta.y
        }
        return result
    }
}

private extension Cell {
    func with(style: Style) -> Cell {
        var copy = self
        copy.style = style
        return copy
    }
}
