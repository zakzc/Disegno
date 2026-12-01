import CoreGraphics

/// How the whole diagram maps onto the small minimap panel: uniform scale, centered, with a margin.
struct MinimapGeometry: Equatable, Sendable {
    let content: CGRect
    let panel: CGSize
    let scale: CGFloat
    private let origin: CGPoint   // panel position of the content's top-left corner

    init(content: CGRect, panel: CGSize, margin: CGFloat = 6) {
        self.content = content
        self.panel = panel
        let width = max(content.width, 1), height = max(content.height, 1)
        let fitted = min(max(panel.width - 2 * margin, 1) / width, max(panel.height - 2 * margin, 1) / height)
        scale = fitted.isFinite && fitted > 0 ? fitted : 1
        origin = CGPoint(x: (panel.width - width * scale) / 2, y: (panel.height - height * scale) / 2)
    }

    func toPanel(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + (point.x - content.minX) * scale, y: origin.y + (point.y - content.minY) * scale)
    }

    func toDiagram(_ point: CGPoint) -> CGPoint {
        CGPoint(x: content.minX + (point.x - origin.x) / scale, y: content.minY + (point.y - origin.y) / scale)
    }

    /// A diagram rectangle (the part on screen) in panel coordinates.
    func panelRect(for rect: CGRect) -> CGRect {
        let corner = toPanel(rect.origin)
        return CGRect(x: corner.x, y: corner.y, width: rect.width * scale, height: rect.height * scale)
    }

    /// Where a drag at `panelPoint` points to in the diagram, kept inside the content.
    func diagramPoint(forPanelPoint panelPoint: CGPoint) -> CGPoint {
        let point = toDiagram(panelPoint)
        return CGPoint(x: min(max(point.x, content.minX), content.maxX), y: min(max(point.y, content.minY), content.maxY))
    }
}
