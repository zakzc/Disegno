import AppKit

/// The infinite canvas: draws the dotted grid and the diagram through a zoom and pan transform, and turns
/// trackpad, mouse and keyboard input into zoom and pan. Read-only until M4.
final class CanvasNSView: NSView {
    var renderer: DiagramRenderer? { didSet { needsDisplay = true } }
    var transform = CanvasTransform() { didSet { needsDisplay = true } }
    var showsGrid = true { didSet { needsDisplay = true } }
    var gridSize: CGFloat = 10 { didSet { needsDisplay = true } }
    var palette = CanvasBackground.light { didSet { needsDisplay = true } }
    /// The page outline when page view is on; `nil` for the infinite canvas.
    var pageRect: CGRect? { didSet { needsDisplay = true } }

    var onZoom: ((CGFloat, CGPoint) -> Void)?
    var onPan: ((CGSize) -> Void)?
    var onSizeChange: ((CGSize) -> Void)?

    private var spaceHeld = false
    private var dragging = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        window?.makeFirstResponder(self)
    }

    override func layout() {
        super.layout()
        onSizeChange?(bounds.size)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(ColorResolver.color(hex: palette.backgroundHex))
        context.fill(dirtyRect)
        if let pageRect { drawPage(pageRect, in: context) }
        if showsGrid { drawGrid(in: context, rect: dirtyRect) }

        guard let renderer else { return }
        context.saveGState()
        context.translateBy(x: transform.offset.x, y: transform.offset.y)
        context.scaleBy(x: transform.scale, y: transform.scale)
        let origin = transform.toDiagram(dirtyRect.origin)
        let visible = CGRect(x: origin.x, y: origin.y, width: dirtyRect.width / transform.scale, height: dirtyRect.height / transform.scale)
        renderer.draw(in: context, visibleRect: visible)
        context.restoreGState()
    }

    /// A lightly tinted page with an outline, in the palette's ink color.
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

    // MARK: Zoom and pan input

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
        dragging = spaceHeld
        if dragging { NSCursor.closedHand.set() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragging else { return }
        onPan?(CGSize(width: event.deltaX, height: event.deltaY))
    }

    override func mouseUp(with event: NSEvent) {
        dragging = false
        updateCursor()
    }

    override func rightMouseDragged(with event: NSEvent) {
        onPan?(CGSize(width: event.deltaX, height: event.deltaY))
    }

    override func otherMouseDragged(with event: NSEvent) {
        onPan?(CGSize(width: event.deltaX, height: event.deltaY))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 {   // space
            spaceHeld = true
            updateCursor()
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

    override func resetCursorRects() {
        if spaceHeld { addCursorRect(bounds, cursor: .openHand) }
    }

    private func updateCursor() {
        window?.invalidateCursorRects(for: self)
        (spaceHeld ? NSCursor.openHand : NSCursor.arrow).set()
    }
}
