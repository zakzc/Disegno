import AppKit

/// Draws one diagram page at 100% on its palette background. Read-only (M2); zoom, pan and editing come later.
final class CanvasNSView: NSView {
    private static let margin: CGFloat = 40

    var renderer: DiagramRenderer? {
        didSet {
            content = renderer?.contentBounds() ?? .zero
            updateSize()
            needsDisplay = true
        }
    }

    private var content = CGRect.zero
    var minimumSize = CGSize.zero {
        didSet { updateSize() }
    }

    override var isFlipped: Bool { true }

    private func updateSize() {
        let width = max(content.width + 2 * Self.margin, minimumSize.width)
        let height = max(content.height + 2 * Self.margin, minimumSize.height)
        setFrameSize(NSSize(width: width, height: height))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let palette = renderer?.palette ?? .light
        context.setFillColor(ColorResolver.color(hex: palette.backgroundHex))
        context.fill(dirtyRect)
        guard let renderer else { return }

        // Content is centered when it is smaller than the window, else anchored at the margin.
        let offsetX = max(Self.margin, (bounds.width - content.width) / 2) - content.minX
        let offsetY = max(Self.margin, (bounds.height - content.height) / 2) - content.minY
        context.saveGState()
        context.translateBy(x: offsetX, y: offsetY)
        renderer.draw(in: context, visibleRect: dirtyRect.offsetBy(dx: -offsetX, dy: -offsetY))
        context.restoreGState()
    }
}
