import AppKit

/// The infinite canvas: draws the grid, the diagram and the selection through a zoom and pan transform,
/// and passes mouse and keyboard input to the `CanvasController`.
final class CanvasNSView: NSView, NSTextViewDelegate, NSMenuItemValidation {
    var controller: CanvasController? { didSet { needsDisplay = true } }
    var transform = CanvasTransform() { didSet { needsDisplay = true } }
    var showsGrid = true { didSet { needsDisplay = true } }
    var gridSize: CGFloat = 10 { didSet { needsDisplay = true } }
    var palette = CanvasBackground.light { didSet { needsDisplay = true } }
    /// The page outline when page view is on; `nil` for the infinite canvas.
    var pageRect: CGRect? { didSet { needsDisplay = true } }
    /// The cell whose label is being edited; setting it opens or closes the in-place editor.
    var editingLabel: String? {
        didSet {
            guard oldValue != editingLabel else { return }
            if let editingLabel { beginEditor(for: editingLabel) } else { removeEditor() }
        }
    }

    var onZoom: ((CGFloat, CGPoint) -> Void)?
    var onPan: ((CGSize) -> Void)?
    var onSizeChange: ((CGSize) -> Void)?
    /// A library item dropped on the canvas: its id and the page point. Returns whether it was used.
    var onDropItem: ((String, CGPoint) -> Bool)?

    private var spaceHeld = false
    private var panning = false
    private var rightDragged = false
    private var editor: LabelTextView?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    // MARK: VoiceOver

    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityLabel() -> String? { "Diagram canvas" }

    /// One element per shape and connector, with the spoken description of "Rectangle, Start, connected to Step".
    override func accessibilityChildren() -> [Any]? { accessibilityElements() }

    private func accessibilityElements() -> [NSAccessibilityElement] {
        guard let controller, let window else { return [] }
        let session = controller.session
        let elements = AccessibilityDescriber.elements(in: DiagramRenderer(page: session.currentPage, palette: controller.palette))
        return elements.map { item in
            let element = NSAccessibilityElement()
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(item.description)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrame(window.convertToScreen(convert(viewRect(item.frame), to: nil)))
            element.setAccessibilitySelected(session.selection.contains(item.id))
            element.setAccessibilityActivationPoint(window.convertToScreen(convert(CGRect(origin: CGPoint(x: viewRect(item.frame).midX, y: viewRect(item.frame).midY), size: .zero), to: nil)).origin)
            return element
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.string])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.string])
    }

    // MARK: Library items dropped from the sidebar

    private func droppedItemID(_ info: NSDraggingInfo) -> String? {
        guard let text = info.draggingPasteboard.string(forType: .string), text.hasPrefix(ShapeLibraryView.dragPrefix) else { return nil }
        return String(text.dropFirst(ShapeLibraryView.dragPrefix.count))
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedItemID(sender) == nil ? [] : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedItemID(sender) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let id = droppedItemID(sender) else { return false }
        let point = transform.toDiagram(convert(sender.draggingLocation, from: nil))
        let used = onDropItem?(id, point) ?? false
        needsDisplay = true
        window?.makeFirstResponder(self)
        return used
    }

    override func viewDidMoveToWindow() {
        window?.makeFirstResponder(self)
        window?.acceptsMouseMovedEvents = true
    }

    override func layout() {
        super.layout()
        onSizeChange?(bounds.size)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(ColorResolver.color(hex: palette.backgroundHex))
        context.fill(dirtyRect)
        if let pageRect { drawPage(pageRect, in: context) }
        if showsGrid { drawGrid(in: context, rect: dirtyRect) }

        guard let controller else { return }
        context.saveGState()
        context.translateBy(x: transform.offset.x, y: transform.offset.y)
        context.scaleBy(x: transform.scale, y: transform.scale)
        let origin = transform.toDiagram(dirtyRect.origin)
        let visible = CGRect(x: origin.x, y: origin.y, width: dirtyRect.width / transform.scale, height: dirtyRect.height / transform.scale)
        controller.renderer.draw(in: context, visibleRect: visible)
        context.restoreGState()

        drawOverlay(in: context, controller: controller)
    }

    private func drawPage(_ page: CGRect, in context: CGContext) {
        let top = transform.toView(page.origin)
        let rect = CGRect(x: top.x, y: top.y, width: page.width * transform.scale, height: page.height * transform.scale)
        context.setFillColor(ColorResolver.color(hex: palette.arrowHex, alpha: 0.07))
        context.fill(rect)
        context.setStrokeColor(ColorResolver.color(hex: palette.arrowHex, alpha: 0.5))
        context.setLineWidth(1)
        context.stroke(rect)
    }

    /// Dots that move and zoom with the diagram. The spacing doubles or halves while zooming, so the
    /// dots stay on the same grid and never get too crowded or too sparse.
    private func drawGrid(in context: CGContext, rect: CGRect) {
        var spacing = max(gridSize, 1) * 2 * transform.scale
        while spacing < 18 { spacing *= 2 }
        while spacing >= 36 { spacing /= 2 }
        let radius: CGFloat = 1.4
        func first(_ offset: CGFloat) -> CGFloat {
            let remainder = offset.truncatingRemainder(dividingBy: spacing)
            return remainder < 0 ? remainder + spacing : remainder
        }
        let startX = first(transform.offset.x), startY = first(transform.offset.y)
        let dots = CGMutablePath()
        var x = startX + floor((rect.minX - startX) / spacing) * spacing
        while x <= rect.maxX + spacing {
            var y = startY + floor((rect.minY - startY) / spacing) * spacing
            while y <= rect.maxY + spacing {
                dots.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                y += spacing
            }
            x += spacing
        }
        context.setFillColor(ColorResolver.color(hex: palette.arrowHex, alpha: CanvasBackground.gridDotOpacity))
        context.addPath(dots)
        context.fillPath()
    }

    // MARK: Selection overlay (system accent color, readable on every palette)

    private func viewRect(_ rect: CGRect) -> CGRect {
        let origin = transform.toView(rect.origin)
        return CGRect(x: origin.x, y: origin.y, width: rect.width * transform.scale, height: rect.height * transform.scale)
    }

    private func drawOverlay(in context: CGContext, controller: CanvasController) {
        let accent = NSColor.controlAccentColor.cgColor
        let renderer = controller.renderer
        let selection = controller.session.selection
        context.saveGState()
        defer { context.restoreGState() }

        var union = CGRect.null
        for id in selection {
            guard let cell = renderer.model.cells[id] else { continue }
            if cell.kind == .edge {
                guard let points = renderer.route(of: id)?.points, points.count >= 2 else { continue }
                context.setStrokeColor(accent.copy(alpha: 0.7) ?? accent)
                context.setLineWidth(3)
                context.addPath(EdgePath.path(points.map(transform.toView), curved: false, rounded: false))
                context.strokePath()
                context.setFillColor(accent)
                for end in [points[0], points[points.count - 1]] {
                    let p = transform.toView(end)
                    context.fill(CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7))
                }
            } else if let bounds = renderer.bounds(of: id) {
                union = union.union(bounds)
                context.saveGState()
                let center = transform.toView(CGPoint(x: bounds.midX, y: bounds.midY))
                context.translateBy(x: center.x, y: center.y)
                context.rotate(by: cell.style.number("rotation", 0) * .pi / 180)
                context.translateBy(x: -center.x, y: -center.y)
                context.setStrokeColor(accent)
                context.setLineWidth(selection.count == 1 ? 1.5 : 1)
                context.stroke(viewRect(bounds))
                context.restoreGState()
            }
        }

        if selection.count == 1, let id = selection.first, renderer.model.cells[id]?.kind == .vertex, let bounds = renderer.bounds(of: id) {
            drawHandles(for: bounds, accent: accent, in: context)
        } else if selection.count > 1, !union.isNull {
            context.setStrokeColor(accent)
            context.setLineWidth(1)
            context.setLineDash(phase: 0, lengths: [5, 4])
            context.stroke(viewRect(union).insetBy(dx: -4, dy: -4))
            context.setLineDash(phase: 0, lengths: [])
        }

        context.setStrokeColor(accent.copy(alpha: 0.9) ?? accent)
        context.setLineWidth(1)
        for guide in controller.guides {
            if guide.axis == .vertical {
                let x = transform.toView(CGPoint(x: guide.position, y: 0)).x
                context.move(to: CGPoint(x: x, y: transform.toView(CGPoint(x: 0, y: guide.from)).y))
                context.addLine(to: CGPoint(x: x, y: transform.toView(CGPoint(x: 0, y: guide.to)).y))
            } else {
                let y = transform.toView(CGPoint(x: 0, y: guide.position)).y
                context.move(to: CGPoint(x: transform.toView(CGPoint(x: guide.from, y: 0)).x, y: y))
                context.addLine(to: CGPoint(x: transform.toView(CGPoint(x: guide.to, y: 0)).x, y: y))
            }
        }
        context.strokePath()

        if let band = controller.rubberBand {
            let rect = viewRect(band)
            context.setFillColor(accent.copy(alpha: 0.12) ?? accent)
            context.fill(rect)
            context.setStrokeColor(accent)
            context.stroke(rect)
        }

        drawEdgeHandles(controller: controller, accent: accent, in: context)
        drawConnectionOverlay(controller: controller, accent: accent, in: context)
    }

    /// Handles of the selected edge: its two ends, its bends and its label.
    private func drawEdgeHandles(controller: CanvasController, accent: CGColor, in context: CGContext) {
        let selection = controller.session.selection
        guard selection.count == 1, let id = selection.first, let cell = controller.renderer.model.cells[id], cell.kind == .edge,
              let route = controller.renderer.route(of: id)?.points, let first = route.first, let last = route.last,
              let geometry = cell.geometry else { return }
        let origin = cell.parent.flatMap { controller.renderer.bounds(of: $0)?.origin } ?? .zero
        context.setLineWidth(1)
        func square(_ page: CGPoint) {
            let p = transform.toView(page)
            let rect = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
            context.setFillColor(NSColor.white.cgColor)
            context.fill(rect)
            context.setStrokeColor(accent)
            context.stroke(rect)
        }
        for bend in geometry.points { square(CGPoint(x: bend.x + origin.x, y: bend.y + origin.y)) }
        for end in [first, last] {
            let p = transform.toView(end)
            context.setFillColor(accent)
            context.fillEllipse(in: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
        }
        if LabelRenderer.text(of: cell) != nil {
            let p = transform.toView(EdgePath.labelPoint(route, geometry: geometry))
            context.setFillColor(accent)
            context.move(to: CGPoint(x: p.x, y: p.y - 5))
            context.addLine(to: CGPoint(x: p.x + 5, y: p.y))
            context.addLine(to: CGPoint(x: p.x, y: p.y + 5))
            context.addLine(to: CGPoint(x: p.x - 5, y: p.y))
            context.fillPath()
        }
    }

    /// Hover arrows around the shape under the pointer, and the line being dragged while connecting.
    private func drawConnectionOverlay(controller: CanvasController, accent: CGColor, in context: CGContext) {
        if controller.showsConnectionArrows, let id = controller.hoverCell, controller.connectionPreview == nil, let bounds = controller.renderer.bounds(of: id) {
            for side in ConnectionSide.allCases {
                let zone = viewRect(controller.arrowZone(side, around: bounds))
                let center = CGPoint(x: zone.midX, y: zone.midY)
                let active = controller.hoverArrow == side
                context.setFillColor(accent.copy(alpha: active ? 1 : 0.55) ?? accent)
                let size: CGFloat = active ? 8.8 : 6.6
                let angle: CGFloat
                switch side {
                case .north: angle = -.pi / 2
                case .east: angle = 0
                case .south: angle = .pi / 2
                case .west: angle = .pi
                }
                context.saveGState()
                context.translateBy(x: center.x, y: center.y)
                context.rotate(by: angle)
                context.move(to: CGPoint(x: size, y: 0))
                context.addLine(to: CGPoint(x: -size * 0.7, y: size))
                context.addLine(to: CGPoint(x: -size * 0.7, y: -size))
                context.fillPath()
                context.restoreGState()
            }
        }

        guard let preview = controller.connectionPreview else { return }
        let from = transform.toView(preview.from), to = transform.toView(preview.to)
        context.setStrokeColor(accent)
        context.setLineWidth(2)
        context.setLineDash(phase: 0, lengths: [6, 4])
        context.move(to: from)
        context.addLine(to: to)
        context.strokePath()
        context.setLineDash(phase: 0, lengths: [])
        if let target = preview.target, let bounds = controller.renderer.bounds(of: target) {
            context.setLineWidth(2.5)
            context.stroke(viewRect(bounds))
            for side in ConnectionSide.allCases {
                let p = transform.toView(side.point(in: bounds))
                context.setFillColor(side == preview.targetSide ? accent : NSColor.white.cgColor)
                context.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
                context.setLineWidth(1)
                context.strokeEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            }
        }
    }

    private func drawHandles(for bounds: CGRect, accent: CGColor, in context: CGContext) {
        context.setLineWidth(1)
        let stemTop = transform.toView(ResizeHandle.rotationHandle(for: bounds, distance: 20 / transform.scale))
        let topCenter = transform.toView(ResizeHandle.top.position(in: bounds))
        context.setStrokeColor(accent)
        context.move(to: topCenter)
        context.addLine(to: stemTop)
        context.strokePath()
        context.setFillColor(accent)
        context.fillEllipse(in: CGRect(x: stemTop.x - 4.5, y: stemTop.y - 4.5, width: 9, height: 9))

        for handle in ResizeHandle.allCases {
            let p = transform.toView(handle.position(in: bounds))
            let square = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
            context.setFillColor(NSColor.white.cgColor)
            context.fill(square)
            context.setStrokeColor(accent)
            context.stroke(square)
        }
    }

    // MARK: Input

    private func diagramPoint(_ event: NSEvent) -> CGPoint {
        transform.toDiagram(convert(event.locationInWindow, from: nil))
    }

    private func modifiers(_ event: NSEvent) -> InputModifiers {
        var result: InputModifiers = []
        if event.modifierFlags.contains(.shift) { result.insert(.shift) }
        if event.modifierFlags.contains(.command) { result.insert(.command) }
        if event.modifierFlags.contains(.option) { result.insert(.option) }
        if event.modifierFlags.contains(.control) { result.insert(.control) }
        return result
    }

    override func scrollWheel(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.modifierFlags.contains(.command) {
            onZoom?(pow(1.01, event.scrollingDeltaY), point)
        } else {
            onPan?(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
        }
    }

    override func magnify(with event: NSEvent) {
        onZoom?(1 + event.magnification, convert(event.locationInWindow, from: nil))
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        commitEditor()
        if spaceHeld {
            panning = true
            NSCursor.closedHand.set()
            return
        }
        controller?.resetPasteOffset()
        controller?.mouseDown(at: diagramPoint(event), modifiers: modifiers(event), clickCount: event.clickCount)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if panning {
            onPan?(CGSize(width: event.deltaX, height: event.deltaY))
        } else {
            controller?.mouseDragged(to: diagramPoint(event), modifiers: modifiers(event))
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        if panning {
            panning = false
            updateCursor()
        } else {
            controller?.mouseUp(at: diagramPoint(event))
        }
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        guard !spaceHeld, let controller else { return }
        let point = diagramPoint(event)
        controller.mouseMoved(to: point)
        needsDisplay = true
        if controller.hoverArrow != nil {
            NSCursor.pointingHand.set()
            return
        }
        switch controller.handle(at: point) {
        case .resize(let handle):
            switch handle {
            case .left, .right: NSCursor.resizeLeftRight.set()
            case .top, .bottom: NSCursor.resizeUpDown.set()
            default: NSCursor.crosshair.set()
            }
        case .rotate, .edgeEnd, .waypoint, .edgeLabel:
            NSCursor.crosshair.set()
        case nil:
            NSCursor.arrow.set()
        }
    }

    override func rightMouseDown(with event: NSEvent) { rightDragged = false }

    override func rightMouseDragged(with event: NSEvent) {
        rightDragged = true
        onPan?(CGSize(width: event.deltaX, height: event.deltaY))
    }

    /// A right-click opens the context menu; a right-drag pans.
    override func rightMouseUp(with event: NSEvent) {
        guard !rightDragged, let controller else { return }
        controller.selectForContextMenu(at: diagramPoint(event))
        needsDisplay = true
        NSMenu.popUpContextMenu(contextMenu(), with: event, for: self)
    }

    override func otherMouseDragged(with event: NSEvent) {
        onPan?(CGSize(width: event.deltaX, height: event.deltaY))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 {   // space
            spaceHeld = true
            updateCursor()
            return
        }
        guard let controller, let key = canvasKey(for: event) else {
            super.keyDown(with: event)
            return
        }
        if controller.keyDown(key, modifiers: modifiers(event)) {
            needsDisplay = true
        } else {
            super.keyDown(with: event)
        }
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 {
            spaceHeld = false
            updateCursor()
        } else {
            super.keyUp(with: event)
        }
    }

    private func canvasKey(for event: NSEvent) -> CanvasKey? {
        switch event.keyCode {
        case 123: .left
        case 124: .right
        case 125: .down
        case 126: .up
        case 51, 117: .delete
        case 53: .escape
        case 36, 76: .return
        case 120: .f2
        case 48: .tab
        default: nil
        }
    }

    override func resetCursorRects() {
        if spaceHeld { addCursorRect(bounds, cursor: .openHand) }
    }

    private func updateCursor() {
        window?.invalidateCursorRects(for: self)
        (spaceHeld ? NSCursor.openHand : NSCursor.arrow).set()
    }

    // MARK: Edit menu actions (the responder chain finds these)

    @objc func copy(_ sender: Any?) {
        guard let text = controller?.copyText() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        controller?.resetPasteOffset()
    }

    @objc func cut(_ sender: Any?) {
        guard let text = controller?.cutText() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        needsDisplay = true
    }

    @objc func paste(_ sender: Any?) {
        guard let controller else { return }
        let board = NSPasteboard.general
        if let text = board.string(forType: .string), controller.paste(text) {
            needsDisplay = true
            return
        }
        let center = transform.toDiagram(CGPoint(x: bounds.midX, y: bounds.midY))
        for (type, mime) in [(NSPasteboard.PasteboardType.png, "image/png"), (.tiff, "image/tiff"), (NSPasteboard.PasteboardType("public.svg-image"), "image/svg+xml")] {
            if let data = board.data(forType: type), controller.pasteImage(data, mimeType: mime, at: center) {
                needsDisplay = true
                return
            }
        }
    }

    override func selectAll(_ sender: Any?) {
        controller?.selectAll()
        needsDisplay = true
    }

    @objc func delete(_ sender: Any?) {
        _ = controller?.keyDown(.delete, modifiers: [])
        needsDisplay = true
    }

    @objc private func duplicateSelection(_ sender: Any?) {
        controller?.duplicate()
        needsDisplay = true
    }

    @objc private func editSelectedLabel(_ sender: Any?) {
        _ = controller?.keyDown(.return, modifiers: [])
    }

    @objc private func clearWaypoints(_ sender: Any?) { controller?.clearWaypoints() }
    @objc private func setAsDefaultStyle(_ sender: Any?) { controller?.setSelectionAsDefaultStyle() }
    @objc private func bringToFront(_ sender: Any?) { controller?.bringToFront() }
    @objc private func sendToBack(_ sender: Any?) { controller?.sendToBack() }
    @objc private func groupSelection(_ sender: Any?) { controller?.group() }
    @objc private func ungroupSelection(_ sender: Any?) { controller?.ungroup() }
    @objc private func editStyle(_ sender: Any?) { controller?.request = .editStyle }
    @objc private func editData(_ sender: Any?) { controller?.request = .editData }
    @objc private func saveAsPreset(_ sender: Any?) { controller?.request = .savePreset }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let hasSelection = !(controller?.session.selection.isEmpty ?? true)
        switch item.action {
        case #selector(copy(_:)), #selector(cut(_:)), #selector(delete(_:)), #selector(duplicateSelection(_:)),
             #selector(bringToFront(_:)), #selector(sendToBack(_:)):
            return hasSelection
        case #selector(groupSelection(_:)):
            return (controller?.session.selection.count ?? 0) > 1
        case #selector(ungroupSelection(_:)), #selector(saveAsPreset(_:)):
            return hasSelection
        case #selector(editStyle(_:)):
            return controller?.rawStyle != nil
        case #selector(editData(_:)):
            return controller?.dataProperties != nil
        case #selector(editSelectedLabel(_:)), #selector(setAsDefaultStyle(_:)):
            return controller?.session.selection.count == 1
        case #selector(clearWaypoints(_:)):
            guard let controller, controller.session.selection.count == 1, let id = controller.session.selection.first else { return false }
            return !(controller.session.currentPage.model.cells[id]?.geometry?.points.isEmpty ?? true)
        case #selector(paste(_:)):
            let types = NSPasteboard.general.types ?? []
            return types.contains(.string) || types.contains(.png) || types.contains(.tiff)
        default:
            return true
        }
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = true
        func add(_ title: String, _ action: Selector, key: String = "") {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
        }
        add("Cut", #selector(cut(_:)))
        add("Copy", #selector(copy(_:)))
        add("Paste", #selector(paste(_:)))
        add("Duplicate", #selector(duplicateSelection(_:)))
        add("Delete", #selector(delete(_:)))
        menu.addItem(.separator())
        add("Edit Label", #selector(editSelectedLabel(_:)))
        add("Clear Waypoints", #selector(clearWaypoints(_:)))
        add("Set as Default Style", #selector(setAsDefaultStyle(_:)))
        menu.addItem(.separator())
        add("Bring to Front", #selector(bringToFront(_:)))
        add("Send to Back", #selector(sendToBack(_:)))
        menu.addItem(.separator())
        add("Group", #selector(groupSelection(_:)))
        add("Ungroup", #selector(ungroupSelection(_:)))
        add("Edit Style…", #selector(editStyle(_:)))
        add("Edit Data…", #selector(editData(_:)))
        add("Save Selection as Preset…", #selector(saveAsPreset(_:)))
        menu.addItem(.separator())
        add("Select All", #selector(selectAll(_:)))
        return menu
    }

    // MARK: In-place label editing

    private func beginEditor(for id: String) {
        guard let controller, let cell = controller.session.currentPage.model.cells[id] else {
            controller?.cancelLabelEditing()
            return
        }
        let renderer = controller.renderer
        var rect: CGRect
        if cell.kind == .edge, let points = renderer.route(of: id)?.points, let geometry = cell.geometry {
            let center = transform.toView(EdgePath.labelPoint(points, geometry: geometry))
            rect = CGRect(x: center.x - 60, y: center.y - 14, width: 120, height: 28)
        } else if let bounds = renderer.bounds(of: id) {
            rect = viewRect(bounds)
        } else {
            controller.cancelLabelEditing()
            return
        }
        rect = CGRect(
            x: rect.midX - max(rect.width, 80) / 2, y: rect.midY - max(rect.height, 28) / 2,
            width: max(rect.width, 80), height: max(rect.height, 28)
        )

        let (baseFont, baseColor) = LabelRenderer.baseStyle(for: cell.style, palette: palette)
        let isHTML = cell.style.flag("html")
        let text = LabelRenderer.text(of: cell) ?? ""

        let view = LabelTextView(frame: rect)
        view.isRichText = isHTML
        view.allowsUndo = true
        view.drawsBackground = true
        view.backgroundColor = NSColor(cgColor: ColorResolver.color(hex: palette.backgroundHex)) ?? .textBackgroundColor
        view.insertionPointColor = baseColor
        view.wantsLayer = true
        view.layer?.borderColor = NSColor.controlAccentColor.cgColor
        view.layer?.borderWidth = 1.5
        view.isVerticallyResizable = false
        view.textContainerInset = NSSize(width: 2, height: 2)
        if isHTML {
            view.textStorage?.setAttributedString(HTMLLabel.attributedString(from: text, base: baseFont, color: baseColor))
        } else {
            view.textStorage?.setAttributedString(HTMLLabel.plain(text, base: baseFont, color: baseColor))
        }
        switch cell.style["align"] {
        case "left": view.alignment = .left
        case "right": view.alignment = .right
        default: view.alignment = .center
        }
        view.scaleUnitSquare(to: NSSize(width: transform.scale, height: transform.scale))
        view.onCommit = { [weak self] in self?.commitEditor() }
        view.delegate = self
        editor = view
        editorStyle = (baseFont, baseColor, isHTML)
        addSubview(view)
        window?.makeFirstResponder(view)
        view.selectAll(nil)
    }

    private var editorStyle: (font: LabelFont, color: NSColor, isHTML: Bool)?

    /// Applies the edited text to the cell and closes the editor.
    private func commitEditor() {
        guard let view = editor, let style = editorStyle, let controller else { return }
        let text = style.isHTML
            ? HTMLLabel.html(from: view.attributedString(), base: style.font, color: style.color)
            : view.string
        removeEditor()
        controller.finishLabelEditing(text: text)
        needsDisplay = true
    }

    private func removeEditor() {
        editor?.removeFromSuperview()
        editor = nil
        editorStyle = nil
        window?.makeFirstResponder(self)
    }
}

/// The text view of the in-place label editor: Esc or ⌘↩ finish editing.
final class LabelTextView: NSTextView {
    var onCommit: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let commandReturn = event.keyCode == 36 && event.modifierFlags.contains(.command)
        if event.keyCode == 53 || commandReturn {
            onCommit?()
        } else {
            super.keyDown(with: event)
        }
    }
}
