import CoreGraphics

/// The zoom and pan of the canvas; all the zoom and pan math lives here so it can be tested.
///
/// A diagram point `p` appears in the view at `offset + p * scale`.
struct CanvasTransform: Equatable, Sendable {
    static let minScale: CGFloat = 0.05   // 5%
    static let maxScale: CGFloat = 8      // 800%
    /// "Fit" never enlarges a diagram beyond 200%, so a tiny diagram does not fill the window.
    static let maxFitScale: CGFloat = 2
    static let fitPadding: CGFloat = 48

    var scale: CGFloat = 1
    var offset: CGPoint = .zero

    static func clamped(_ scale: CGFloat) -> CGFloat {
        min(max(scale, minScale), maxScale)
    }

    /// Zooms by `factor`, keeping the point under `anchor` (view coordinates) where it is.
    func scaled(by factor: CGFloat, around anchor: CGPoint) -> CanvasTransform {
        let newScale = Self.clamped(scale * factor)
        let ratio = newScale / scale
        return CanvasTransform(
            scale: newScale,
            offset: CGPoint(x: anchor.x - (anchor.x - offset.x) * ratio, y: anchor.y - (anchor.y - offset.y) * ratio)
        )
    }

    func panned(by delta: CGSize) -> CanvasTransform {
        CanvasTransform(scale: scale, offset: CGPoint(x: offset.x + delta.width, y: offset.y + delta.height))
    }

    func toView(_ point: CGPoint) -> CGPoint {
        CGPoint(x: offset.x + point.x * scale, y: offset.y + point.y * scale)
    }

    func toDiagram(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - offset.x) / scale, y: (point.y - offset.y) / scale)
    }

    /// All the content, centered, with some space around it.
    static func fit(content: CGRect, in view: CGSize, padding: CGFloat = fitPadding) -> CanvasTransform {
        guard content.width > 0, content.height > 0, view.width > 0, view.height > 0 else { return CanvasTransform() }
        let availableWidth = max(view.width - 2 * padding, 1)
        let availableHeight = max(view.height - 2 * padding, 1)
        let fitted = min(availableWidth / content.width, availableHeight / content.height, maxFitScale)
        return centered(content: content, in: view, scale: clamped(fitted))
    }

    /// 100%, centered on the content.
    static func actualSize(content: CGRect, in view: CGSize) -> CanvasTransform {
        centered(content: content, in: view, scale: 1)
    }

    private static func centered(content: CGRect, in view: CGSize, scale: CGFloat) -> CanvasTransform {
        CanvasTransform(
            scale: scale,
            offset: CGPoint(x: view.width / 2 - content.midX * scale, y: view.height / 2 - content.midY * scale)
        )
    }

    /// The zoom as shown in the zoom capsule, for example 125.
    var percent: Int { Int((scale * 100).rounded()) }

    /// `true` for a transform that was never changed: such a diagram is fitted when it opens.
    var isUntouched: Bool { self == CanvasTransform() }
}
