import CoreGraphics
import Foundation
import Observation

struct InputModifiers: OptionSet, Sendable {
    let rawValue: Int
    static let shift = InputModifiers(rawValue: 1)
    static let command = InputModifiers(rawValue: 2)
    static let option = InputModifiers(rawValue: 4)
    static let control = InputModifiers(rawValue: 8)
}

enum CanvasKey: Equatable, Sendable {
    case left, right, up, down, delete, escape, `return`, f2, tab
    case character(String)
}

enum CanvasHandle: Equatable, Sendable {
    case resize(ResizeHandle)
    case rotate
    case edgeEnd(EditCommands.EdgeEnd)
    case waypoint(Int)
    case edgeLabel
}

/// The line drawn while connecting: from where it starts to the pointer, and what it would connect to.
struct ConnectionPreview: Equatable, Sendable {
    var from: CGPoint
    var to: CGPoint
    var target: String?
    var targetSide: ConnectionSide?
}

/// Something the editor window should show on the controller's behalf (a menu item or context menu asked for it).
enum EditorRequest: Identifiable, Equatable {
    case editStyle, savePreset, editData
    var id: Self { self }
}

/// Turns mouse and keyboard input on the canvas into selection and edits. It knows nothing about
/// `NSView`: the view passes in points in page coordinates, so all of this can be tested.
@MainActor
@Observable
final class CanvasController {
    let session: DiagramSession
    var palette: CanvasBackground
    /// The current zoom, so hit areas and snapping distances stay the same size on screen.
    var scale: CGFloat = 1
    var snapsToGrid = true
    var snapsToGuides = true
    /// Whether hovering a shape shows its connection arrows.
    var showsConnectionArrows = true
    /// The layer new shapes and pastes go to, if the user picked one.
    var activeLayerID: String?
    var request: EditorRequest?

    // Find (see `CanvasController+Find`).
    var showsFind = false
    var findQuery = ""
    var findMatches: [String] = []
    var findIndex: Int?
    /// Asks the canvas to scroll a diagram rectangle into view.
    @ObservationIgnored var onReveal: ((CGRect) -> Void)?

    private(set) var rubberBand: CGRect?
    private(set) var guides: [GuideLine] = []
    /// The cell whose label is being edited in place, if any.
    private(set) var editingLabel: String?
    /// The shape under the pointer (its arrows are shown) and the arrow the pointer is on.
    private(set) var hoverCell: String?
    private(set) var hoverArrow: ConnectionSide?
    private(set) var connectionPreview: ConnectionPreview?

    private enum Mode {
        case idle
        /// `deferred` is a cell to select on release if the mouse did not move (a click inside a selected group).
        case pending(start: CGPoint, deferred: String?)
        case moving(start: CGPoint, applied: CGSize, startBounds: CGRect, others: [CGRect])
        case resizing(id: String, handle: ResizeHandle, startBounds: CGRect)
        case rotating(id: String, center: CGPoint)
        case banding(start: CGPoint, additive: Bool, previous: Set<String>)
        case connecting(source: String, side: ConnectionSide, start: CGPoint, dragged: Bool)
        case draggingEnd(edge: String, end: EditCommands.EdgeEnd)
        case draggingWaypoint(edge: String, index: Int)
        case draggingLabel(edge: String)
    }

    @ObservationIgnored private var mode = Mode.idle
    @ObservationIgnored private var cache: (revision: Int, pageID: String, palette: CanvasBackground, renderer: DiagramRenderer)?
    @ObservationIgnored private var pasteCount = 0

    init(session: DiagramSession, palette: CanvasBackground) {
        self.session = session
        self.palette = palette
    }

    /// The renderer for the current state; rebuilt only when the file, page or palette changed.
    var renderer: DiagramRenderer {
        if let cache, cache.revision == session.revision, cache.pageID == session.currentPageID, cache.palette == palette {
            return cache.renderer
        }
        let fresh = DiagramRenderer(page: session.currentPage, palette: palette)
        cache = (session.revision, session.currentPageID, palette, fresh)
        return fresh
    }

    var gridSize: CGFloat {
        let value = Double(session.currentPage.extraAttributes["gridSize"] ?? "") ?? 10
        return value > 0 ? CGFloat(value) : 10
    }

    var model: GraphModel { session.currentPage.model }

    // MARK: Handles

    /// The handle under `point` for the one selected shape (resize, rotate) or edge (ends, bends, label).
    func handle(at point: CGPoint) -> CanvasHandle? {
        guard session.selection.count == 1, let id = session.selection.first, let cell = model.cells[id] else { return nil }
        let radius = 6 / scale
        func near(_ other: CGPoint) -> Bool { abs(point.x - other.x) <= radius && abs(point.y - other.y) <= radius }

        if cell.kind == .edge {
            guard let route = renderer.route(of: id)?.points, let first = route.first, let last = route.last,
                  let geometry = cell.geometry else { return nil }
            let origin = parentOrigin(of: cell)
            for (index, bend) in geometry.points.enumerated() where near(CGPoint(x: bend.x + origin.x, y: bend.y + origin.y)) {
                return .waypoint(index)
            }
            if near(first) { return .edgeEnd(.source) }
            if near(last) { return .edgeEnd(.target) }
            if LabelRenderer.text(of: cell) != nil, near(EdgePath.labelPoint(route, geometry: geometry)) { return .edgeLabel }
            return nil
        }

        guard cell.kind == .vertex, let bounds = renderer.bounds(of: id) else { return nil }
        for handle in ResizeHandle.allCases where near(handle.position(in: bounds)) { return .resize(handle) }
        return near(ResizeHandle.rotationHandle(for: bounds, distance: 20 / scale)) ? .rotate : nil
    }

    // MARK: Hover and arrows

    /// Updates which shape shows its connection arrows. Called as the pointer moves over the canvas.
    func mouseMoved(to point: CGPoint) {
        guard case .idle = mode else { return }
        if let cell = hoverCell, let bounds = renderer.bounds(of: cell) {
            if let side = arrow(at: point, around: bounds) {
                hoverArrow = side
                return
            }
            hoverArrow = nil
            // Keep the arrows while the pointer crosses the gap between the shape and an arrow.
            if bounds.insetBy(dx: -46 / scale, dy: -46 / scale).contains(point), renderer.hitTest(point, tolerance: 4 / scale) == nil {
                return
            }
        }
        hoverArrow = nil
        if let hit = renderer.hitTest(point, tolerance: 4 / scale), model.cells[hit]?.kind == .vertex {
            hoverCell = hit
        } else {
            hoverCell = nil
        }
    }

    static let arrowDistance: CGFloat = 28
    static let arrowHalfSize: CGFloat = 13.2

    /// The area of a hover arrow: a small square outside the middle of a side, with a gap between it and the shape.
    func arrowZone(_ side: ConnectionSide, around bounds: CGRect) -> CGRect {
        // On screen: the arrow's center is 28 points from the side (a clear gap), and the area is 26.4 points wide.
        let distance = Self.arrowDistance / scale, half = Self.arrowHalfSize / scale
        let anchor = side.point(in: bounds)
        let center: CGPoint
        switch side {
        case .north: center = CGPoint(x: anchor.x, y: anchor.y - distance)
        case .south: center = CGPoint(x: anchor.x, y: anchor.y + distance)
        case .west: center = CGPoint(x: anchor.x - distance, y: anchor.y)
        case .east: center = CGPoint(x: anchor.x + distance, y: anchor.y)
        }
        return CGRect(x: center.x - half, y: center.y - half, width: half * 2, height: half * 2)
    }

    private func arrow(at point: CGPoint, around bounds: CGRect) -> ConnectionSide? {
        guard showsConnectionArrows else { return nil }
        return ConnectionSide.allCases.first { arrowZone($0, around: bounds).contains(point) }
    }

    // MARK: Mouse

    func mouseDown(at point: CGPoint, modifiers: InputModifiers, clickCount: Int) {
        let additive = modifiers.contains(.shift) || modifiers.contains(.command)

        if let cell = hoverCell, let bounds = renderer.bounds(of: cell), let side = arrow(at: point, around: bounds) {
            mode = .connecting(source: cell, side: side, start: point, dragged: false)
            return
        }

        if let handle = handle(at: point), let id = session.selection.first {
            switch handle {
            case .resize(let resize):
                guard let bounds = renderer.bounds(of: id) else { return }
                session.beginGesture()
                mode = .resizing(id: id, handle: resize, startBounds: bounds)
            case .rotate:
                guard let bounds = renderer.bounds(of: id) else { return }
                session.beginGesture()
                mode = .rotating(id: id, center: CGPoint(x: bounds.midX, y: bounds.midY))
            case .edgeEnd(let end):
                mode = .draggingEnd(edge: id, end: end)
            case .waypoint(let index):
                if clickCount >= 2 {
                    perform(EditCommands.removeWaypoint(id, index: index, in: model), "Remove Waypoint")
                    mode = .idle
                } else {
                    session.beginGesture()
                    mode = .draggingWaypoint(edge: id, index: index)
                }
            case .edgeLabel:
                session.beginGesture()
                mode = .draggingLabel(edge: id)
            }
            return
        }

        guard let hit = renderer.hitTest(point, tolerance: 4 / scale) else {
            if !additive { session.selection = [] }
            mode = .banding(start: point, additive: additive, previous: session.selection)
            return
        }
        let target = renderer.selectionTarget(for: hit, selection: session.selection)
        if clickCount >= 2 {
            session.selection = [target]
            beginLabelEditing(target)
            mode = .idle
            return
        }
        if additive {
            if session.selection.contains(target) {
                session.selection.remove(target)
                mode = .idle
                return
            }
            session.selection.insert(target)
        } else if !session.selection.contains(target) {
            if hasSelectedAncestor(target) {
                // Dragging a child of a selected group moves the group; a plain click selects the child.
                mode = .pending(start: point, deferred: target)
                return
            }
            session.selection = [target]
        }
        mode = .pending(start: point, deferred: nil)
    }

    func mouseDragged(to point: CGPoint, modifiers: InputModifiers) {
        switch mode {
        case .idle:
            break
        case .pending(let start, _):
            guard hypot(point.x - start.x, point.y - start.y) >= 3 / scale else { return }
            session.beginGesture()
            if let id = session.selection.first, session.selection.count == 1, let edge = model.cells[id], edge.kind == .edge,
               edge.source != nil || edge.target != nil, let route = renderer.route(of: id)?.points {
                // Dragging a connected edge bends it: a waypoint is added where the drag started.
                applyLive(EditCommands.addWaypoint(id, at: start, route: route, in: model))
                let origin = parentOrigin(of: edge)
                let points = model.cells[id]?.geometry?.points ?? []
                let index = points.indices.min { lhs, rhs in
                    hypot(points[lhs].x + origin.x - start.x, points[lhs].y + origin.y - start.y)
                        < hypot(points[rhs].x + origin.x - start.x, points[rhs].y + origin.y - start.y)
                } ?? 0
                mode = .draggingWaypoint(edge: id, index: index)
                mouseDragged(to: point, modifiers: modifiers)
                return
            }
            mode = .moving(start: start, applied: .zero, startBounds: movingBounds(), others: otherBounds())
            mouseDragged(to: point, modifiers: modifiers)
        case .moving(let start, let applied, let startBounds, let others):
            let raw = CGSize(width: point.x - start.x, height: point.y - start.y)
            let delta: CGSize
            if modifiers.contains(.option) {
                delta = raw
                guides = []
            } else {
                let snapped = Snapping.move(
                    startBounds, by: raw, others: snapsToGuides ? others : [], gridSize: snapsToGrid ? gridSize : nil,
                    guides: snapsToGuides, tolerance: 5 / scale
                )
                delta = snapped.delta
                guides = snapped.guides
            }
            let step = CGSize(width: delta.width - applied.width, height: delta.height - applied.height)
            if step != .zero { applyLive(EditCommands.move(session.selection, by: step, in: model)) }
            mode = .moving(start: start, applied: delta, startBounds: startBounds, others: others)
        case .resizing(let id, let handle, let startBounds):
            let rect = handle.resized(
                startBounds, to: point, keepAspect: modifiers.contains(.shift), fromCenter: modifiers.contains(.option),
                gridSize: snapsToGrid ? gridSize : nil
            )
            applyLive(EditCommands.resize(id, to: rect, in: model))
        case .rotating(let id, let center):
            let angle = Rotation.angle(center: center, to: point, snap: modifiers.contains(.shift))
            guard var style = model.cells[id]?.style else { return }
            style["rotation"] = angle == 0 ? nil : Self.format(angle)
            applyLive(.setStyle(id, style))
        case .connecting(let source, let side, let start, let dragged):
            guard dragged || hypot(point.x - start.x, point.y - start.y) >= 3 / scale else { return }
            mode = .connecting(source: source, side: side, start: start, dragged: true)
            guard let bounds = renderer.bounds(of: source) else { return }
            connectionPreview = preview(from: side.point(in: bounds), to: point, excluding: source)
        case .draggingEnd(let edge, let end):
            guard let route = renderer.route(of: edge)?.points, let fixed = end == .source ? route.last : route.first else { return }
            connectionPreview = preview(from: fixed, to: point, excluding: nil)
        case .draggingWaypoint(let edge, let index):
            applyLive(EditCommands.moveWaypoint(edge, index: index, to: point, in: model))
        case .draggingLabel(let edge):
            if let route = renderer.route(of: edge)?.points {
                applyLive(EditCommands.moveEdgeLabel(edge, to: point, route: route, in: model))
            }
        case .banding(let start, let additive, let previous):
            let rect = CGRect(x: min(start.x, point.x), y: min(start.y, point.y), width: abs(point.x - start.x), height: abs(point.y - start.y))
            rubberBand = rect
            let inside = Set(renderer.cells(in: rect))
            session.selection = additive ? previous.union(inside) : inside
        }
    }

    func mouseUp(at point: CGPoint) {
        switch mode {
        case .connecting(let source, let side, _, let dragged):
            if dragged { finishConnection(from: source, side: side) } else { cloneAndConnect(source, side: side) }
        case .draggingEnd(let edge, let end):
            finishReconnect(edge, end: end, at: point)
        case .draggingWaypoint: session.endGesture(actionName: "Move Waypoint")
        case .draggingLabel: session.endGesture(actionName: "Move Label")
        case .pending(_, let deferred?): session.selection = [deferred]
        case .moving: session.endGesture(actionName: "Move")
        case .resizing: session.endGesture(actionName: "Resize")
        case .rotating: session.endGesture(actionName: "Rotate")
        default: break
        }
        mode = .idle
        guides = []
        rubberBand = nil
        connectionPreview = nil
    }

    // MARK: Keyboard

    /// `true` if the key was used, so the view does not pass it on.
    func keyDown(_ key: CanvasKey, modifiers: InputModifiers) -> Bool {
        switch key {
        case .escape:
            switch mode {
            case .moving, .resizing, .rotating, .draggingWaypoint, .draggingLabel:
                session.cancelGesture()
                mode = .idle
                guides = []
            case .connecting, .draggingEnd:
                mode = .idle
                connectionPreview = nil
            case .banding:
                mode = .idle
                rubberBand = nil
            default:
                if editingLabel != nil { cancelLabelEditing() } else { session.selection = [] }
            }
            return true
        case .left, .right, .up, .down:
            return nudge(key, modifiers: modifiers)
        case .delete:
            guard !session.selection.isEmpty else { return false }
            perform(
                EditCommands.delete(session.selection, withConnectedEdges: modifiers.contains(.command), in: model, endpoints: routeEnds),
                "Delete"
            )
            return true
        case .return, .f2:
            guard session.selection.count == 1, let id = session.selection.first else { return false }
            beginLabelEditing(id)
            return true
        case .tab:
            return editingLabel == nil && selectNeighbor(forward: !modifiers.contains(.shift))
        case .character(let text):
            return command(text.lowercased(), modifiers: modifiers)
        }
    }

    private func command(_ character: String, modifiers: InputModifiers) -> Bool {
        guard modifiers.contains(.command) else { return false }
        switch (character, modifiers.contains(.shift)) {
        case ("a", false): selectAll()
        case ("i", true): selectVertices()
        case ("e", true): selectEdges()
        case ("d", false): return duplicate()
        default: return false
        }
        return true
    }

    private func nudge(_ key: CanvasKey, modifiers: InputModifiers) -> Bool {
        guard !session.selection.isEmpty else { return false }
        var dx: CGFloat = 0, dy: CGFloat = 0
        switch key {
        case .left: dx = -1
        case .right: dx = 1
        case .up: dy = -1
        default: dy = 1
        }
        let resizing = modifiers.contains(.shift) && (modifiers.contains(.option) || modifiers.contains(.command))
        if resizing {
            // ⌥⇧ arrows resize by 1 point, ⌘⇧ arrows by a grid step.
            guard session.selection.count == 1, let id = session.selection.first, let bounds = renderer.bounds(of: id) else { return true }
            let step = modifiers.contains(.option) ? 1 : gridSize
            let resized = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width + dx * step, height: bounds.height + dy * step)
            perform(EditCommands.resize(id, to: resized, in: model), "Resize")
        } else {
            let step = modifiers.contains(.shift) ? gridSize : 1
            perform(EditCommands.move(session.selection, by: CGSize(width: dx * step, height: dy * step), in: model), "Move")
        }
        return true
    }

    // MARK: Selection and arrangement

    /// A right-click selects what is under the pointer (unless it is already selected) before the menu opens.
    func selectForContextMenu(at point: CGPoint) {
        guard let hit = renderer.hitTest(point, tolerance: 4 / scale) else {
            session.selection = []
            return
        }
        let target = renderer.selectionTarget(for: hit, selection: session.selection)
        if !session.selection.contains(target) { session.selection = [target] }
    }

    func selectAll() { session.selection = Set(topLevelCells { _ in true }) }
    func selectVertices() { session.selection = Set(topLevelCells { $0.kind == .vertex }) }
    func selectEdges() { session.selection = Set(topLevelCells { $0.kind == .edge }) }

    func bringToFront() { perform(EditCommands.bringToFront(session.selection, in: model), "Bring to Front") }
    func sendToBack() { perform(EditCommands.sendToBack(session.selection, in: model), "Send to Back") }

    // MARK: Clipboard

    func copyText() -> String? {
        guard !session.selection.isEmpty else { return nil }
        return Clipboard.xml(for: session.selection, in: model, endpoints: routeEnds)
    }

    /// Returns the copied text and removes the selection (⌫ rules: connected edges stay loose).
    func cutText() -> String? {
        guard let text = copyText() else { return nil }
        _ = keyDown(.delete, modifiers: [])
        return text
    }

    @discardableResult
    func paste(_ text: String) -> Bool {
        guard let layer = activeLayer else { return false }
        pasteCount += 1
        let step = gridSize * CGFloat(pasteCount)
        guard let result = Clipboard.paste(text, into: model, parent: layer, offset: CGSize(width: step, height: step)) else { return false }
        perform(result.operation, "Paste")
        session.selection = Set(result.selection)
        return true
    }

    func resetPasteOffset() { pasteCount = 0 }

    /// Adds a picture from another app as an image cell centered on `point`.
    @discardableResult
    func pasteImage(_ data: Data, mimeType: String, at point: CGPoint) -> Bool {
        guard let layer = activeLayer else { return false }
        var id = DiagramFile.randomPageID()
        while model.cells[id] != nil { id = DiagramFile.randomPageID() }
        guard let cell = Clipboard.imageCell(from: data, mimeType: mimeType, id: id, parent: layer, center: point) else { return false }
        perform(.add(cell), "Paste Image")
        session.selection = [id]
        return true
    }

    @discardableResult
    func duplicate() -> Bool {
        guard !session.selection.isEmpty,
              let result = Clipboard.duplicate(session.selection, in: model, offset: CGSize(width: gridSize, height: gridSize), endpoints: routeEnds)
        else { return false }
        perform(result.operation, "Duplicate")
        session.selection = Set(result.selection)
        return true
    }

    // MARK: Labels

    func beginLabelEditing(_ id: String) {
        guard let kind = model.cells[id]?.kind, kind == .vertex || kind == .edge || kind == .other else { return }
        editingLabel = id
    }

    func finishLabelEditing(text: String) {
        guard let id = editingLabel else { return }
        editingLabel = nil
        let current = model.cells[id].flatMap(LabelRenderer.text(of:)) ?? ""
        guard text != current else { return }
        perform(EditCommands.setLabel(id, to: text, in: model), "Edit Label")
    }

    func cancelLabelEditing() { editingLabel = nil }

    // MARK: Connecting

    private func cloneAndConnect(_ source: String, side: ConnectionSide) {
        guard let result = EditCommands.cloneAndConnect(source, side: side, edgeStyle: session.defaultEdgeStyle, in: model) else { return }
        perform(result.operation, "Add Connected Shape")
        session.selection = [result.cloneID]
        hoverCell = nil
        hoverArrow = nil
    }

    /// What the pointer would connect to: the shape under it (or the container), and a connection point it is near.
    private func preview(from start: CGPoint, to point: CGPoint, excluding source: String?) -> ConnectionPreview {
        var target = renderer.hitTest(point, tolerance: 4 / scale).flatMap { model.cells[$0]?.kind == .vertex ? $0 : nil }
            ?? renderer.containerAt(point)
        if target == source { target = nil }
        var side: ConnectionSide?
        var end = point
        if let target, let bounds = renderer.bounds(of: target) {
            side = ConnectionPoints.side(near: point, in: bounds, tolerance: 8 / scale)
            if let side { end = side.point(in: bounds) }
        }
        return ConnectionPreview(from: start, to: end, target: target, targetSide: side)
    }

    private func finishConnection(from source: String, side: ConnectionSide) {
        defer { connectionPreview = nil }
        guard let preview = connectionPreview else { return }
        var style = Style(session.defaultEdgeStyle ?? DefaultStyles.edge)
        style["exitX"] = side.constraint.x
        style["exitY"] = side.constraint.y
        let result: EditCommands.ConnectResult?
        if let target = preview.target {
            if let targetSide = preview.targetSide {
                style["entryX"] = targetSide.constraint.x
                style["entryY"] = targetSide.constraint.y
            }
            result = EditCommands.connect(from: source, to: target, style: style.serialized(), in: model)
        } else {
            result = EditCommands.connectToPoint(from: source, at: preview.to, style: style.serialized(), in: model)
        }
        guard let result else { return }
        perform(result.operation, "Connect")
        session.selection = [result.edgeID]
    }

    private func finishReconnect(_ edge: String, end: EditCommands.EdgeEnd, at point: CGPoint) {
        defer { connectionPreview = nil }
        guard let preview = connectionPreview else { return }
        let terminal: EditCommands.Terminal = preview.target.map { .shape($0, side: preview.targetSide) } ?? .point(preview.to)
        perform(EditCommands.reconnect(edge, end: end, to: terminal, in: model), "Reconnect")
    }

    func clearWaypoints() {
        guard session.selection.count == 1, let id = session.selection.first else { return }
        perform(EditCommands.clearWaypoints(id, in: model), "Clear Waypoints")
    }

    // MARK: Library items and default styles

    /// Puts a library item on the canvas at `point` (inside a container if dropped on one) and selects it.
    /// Presets, and shapes that come with text, open that text for editing.
    func insert(_ item: LibraryItem, at point: CGPoint) {
        if item.kind != .edge, insertOnArrow(item, at: point) { return }
        let container = renderer.containerAt(point) ?? activeLayer
        guard let result = Insertion.insert(
            item, at: point, into: model, parent: container, gridSize: snapsToGrid ? gridSize : nil,
            defaultVertexStyle: session.defaultVertexStyle, defaultEdgeStyle: session.defaultEdgeStyle
        ) else { return }
        perform(result.operation, "Add \(item.title)")
        session.selection = Set(result.selection)
        if let target = result.editTarget, item.kind != .edge {
            let hasText = session.currentPage.model.cells[target].flatMap(LabelRenderer.text(of:)) != nil
            if item.kind == .preset || hasText { beginLabelEditing(target) }
        }
    }

    /// Remembers the look of the selected shape or edge as the default for new ones.
    /// A library item dropped on a shape's hover arrow lands beside that shape and is connected to it.
    private func insertOnArrow(_ item: LibraryItem, at point: CGPoint) -> Bool {
        let reach = (Self.arrowDistance + Self.arrowHalfSize) / scale
        var found: (id: String, side: ConnectionSide, bounds: CGRect)?
        for id in model.drawOrder().reversed() where model.cells[id]?.kind == .vertex && model.isVisible(id) && !model.isLocked(id) {
            guard let bounds = renderer.bounds(of: id), bounds.insetBy(dx: -reach, dy: -reach).contains(point),
                  let side = arrow(at: point, around: bounds) else { continue }
            found = (id, side, bounds)
            break
        }
        guard let (source, side, bounds) = found,
              let size = (try? DrawioReader.read(Data(item.xml.utf8)).file.pages.first?.model)?.topLevelBounds()?.size else { return false }
        let gap: CGFloat = 60
        var center = CGPoint(x: bounds.midX, y: bounds.midY)
        switch side {
        case .east: center.x = bounds.maxX + gap + size.width / 2
        case .west: center.x = bounds.minX - gap - size.width / 2
        case .south: center.y = bounds.maxY + gap + size.height / 2
        case .north: center.y = bounds.minY - gap - size.height / 2
        }
        guard let inserted = Insertion.insert(
            item, at: center, into: model, parent: activeLayer, gridSize: nil,
            defaultVertexStyle: session.defaultVertexStyle, defaultEdgeStyle: session.defaultEdgeStyle
        ), inserted.selection.count == 1, let shape = inserted.selection.first else { return false }
        var after = model
        guard (try? after.apply(inserted.operation)) != nil else { return false }
        var style = Style(session.defaultEdgeStyle ?? DefaultStyles.edge)
        style["exitX"] = side.constraint.x
        style["exitY"] = side.constraint.y
        guard let link = EditCommands.connect(from: source, to: shape, style: style.serialized(), in: after) else { return false }
        perform(.batch([inserted.operation, link.operation]), "Add \(item.title)")
        session.selection = [shape]
        hoverArrow = nil
        return true
    }

    func setSelectionAsDefaultStyle() {
        guard session.selection.count == 1, let id = session.selection.first, let cell = model.cells[id] else { return }
        let visual = DefaultStyles.visualStyle(from: cell.style)
        if cell.kind == .edge {
            session.defaultEdgeStyle = visual.isEmpty ? nil : visual
        } else {
            session.defaultVertexStyle = visual.isEmpty ? nil : visual
        }
    }

    func clearDefaultStyles() {
        session.defaultVertexStyle = nil
        session.defaultEdgeStyle = nil
    }

    // MARK: Private

    private func parentOrigin(of cell: Cell) -> CGPoint {
        guard let parent = cell.parent, let bounds = renderer.bounds(of: parent) else { return .zero }
        return bounds.origin
    }

    /// An edit that is part of the current gesture (a drag in progress).
    private func applyLive(_ operation: ModelOperation) {
        do {
            try session.apply(operation)
        } catch {
            NSLog("Disegno: edit failed: \(error)")
        }
    }

    func perform(_ operation: ModelOperation, _ name: String) {
        guard operation != .batch([]) else { return }
        do {
            try session.perform(operation, actionName: name)
        } catch {
            NSLog("Disegno: \(name) failed: \(error)")
        }
    }

    var routeEnds: (String) -> (CGPoint, CGPoint)? {
        { [renderer] id in
            guard let points = renderer.route(of: id)?.points, let first = points.first, let last = points.last else { return nil }
            return (first, last)
        }
    }

    /// The selected cells that are not inside another selected cell, as one rectangle.
    private func movingBounds() -> CGRect {
        var result = CGRect.null
        for id in EditCommands.topLevel(session.selection, in: model) {
            if let bounds = renderer.bounds(of: id) {
                result = result.union(bounds)
            } else if let points = renderer.route(of: id)?.points {
                for point in points { result = result.union(CGRect(origin: point, size: .zero)) }
            }
        }
        return result.isNull ? .zero : result
    }

    /// Bounds of the visible shapes the moving selection can line up with.
    private func otherBounds() -> [CGRect] {
        var moving: Set<String> = []
        for id in EditCommands.topLevel(session.selection, in: model) { moving.formUnion(EditCommands.subtree(of: id, in: model)) }
        var result: [CGRect] = []
        for id in model.drawOrder() where !moving.contains(id) && model.isVisible(id) && result.count < 500 {
            if model.cells[id]?.kind == .vertex, let bounds = renderer.bounds(of: id) { result.append(bounds) }
        }
        return result
    }

    private func hasSelectedAncestor(_ id: String) -> Bool {
        var current = model.cells[id]?.parent
        var steps = 0
        while let ancestor = current, steps < 100_000 {
            if session.selection.contains(ancestor) { return true }
            current = model.cells[ancestor]?.parent
            steps += 1
        }
        return false
    }

    private func topLevelCells(_ include: (Cell) -> Bool) -> [String] {
        var result: [String] = []
        for layer in model.childOrder[model.rootID] ?? [] {
            for id in model.childOrder[layer] ?? [] where model.isVisible(id) && !model.isLocked(id) {
                if let cell = model.cells[id], include(cell) { result.append(id) }
            }
        }
        return result
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}
