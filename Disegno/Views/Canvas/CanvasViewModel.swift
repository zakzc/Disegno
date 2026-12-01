import CoreGraphics
import Observation

/// Zoom and pan of the canvas, and what the zoom buttons do. The canvas view reads `transform`
/// and reports gestures back through these methods.
@MainActor
@Observable
final class CanvasViewModel {
    static let zoomStep: CGFloat = 1.25

    private(set) var transform = CanvasTransform()
    var viewSize = CGSize.zero {
        didSet {
            guard viewSize != oldValue else { return }
            if pendingFit { applyPendingFit() }
        }
    }
    private(set) var contentBounds = CGRect.zero

    /// Called after every change the user makes (not when a diagram opens), so it can be saved.
    @ObservationIgnored var onChange: ((CanvasTransform) -> Void)?
    @ObservationIgnored private var pendingFit = false

    /// What part of the diagram is on screen, for drawing only that part.
    var visibleDiagramRect: CGRect {
        let origin = transform.toDiagram(.zero)
        return CGRect(x: origin.x, y: origin.y, width: viewSize.width / transform.scale, height: viewSize.height / transform.scale)
    }

    /// Call when a diagram or page opens. A view that was never changed is fitted once the view size is known.
    func setContent(_ bounds: CGRect, savedView: CanvasTransform) {
        contentBounds = bounds
        if savedView.isUntouched {
            pendingFit = true
            transform = CanvasTransform()
            applyPendingFit()
        } else {
            pendingFit = false
            transform = savedView
        }
    }

    private func applyPendingFit() {
        guard viewSize.width > 0, viewSize.height > 0 else { return }
        pendingFit = false
        transform = CanvasTransform.fit(content: contentBounds, in: viewSize)
    }

    // MARK: User actions

    func zoomIn() { zoom(by: Self.zoomStep, around: viewCenter) }
    func zoomOut() { zoom(by: 1 / Self.zoomStep, around: viewCenter) }

    func zoom(by factor: CGFloat, around anchor: CGPoint) {
        apply(transform.scaled(by: factor, around: anchor))
    }

    func pan(by delta: CGSize) {
        apply(transform.panned(by: delta))
    }

    func fit() {
        guard !contentBounds.isEmpty else { return }
        apply(CanvasTransform.fit(content: contentBounds, in: viewSize))
    }

    func actualSize() {
        guard !contentBounds.isEmpty else { return }
        apply(CanvasTransform.actualSize(content: contentBounds, in: viewSize))
    }

    /// Scrolls so `rect` (diagram coordinates) is on screen, centered; the zoom stays. Does nothing if it already is.
    func reveal(_ rect: CGRect) {
        guard viewSize.width > 0, viewSize.height > 0, !visibleDiagramRect.contains(rect) else { return }
        let center = transform.toView(CGPoint(x: rect.midX, y: rect.midY))
        pan(by: CGSize(width: viewSize.width / 2 - center.x, height: viewSize.height / 2 - center.y))
    }

    /// Scrolls so the diagram point is in the middle of the view; the zoom stays.
    func center(on point: CGPoint) {
        guard viewSize.width > 0, viewSize.height > 0 else { return }
        let current = transform.toView(point)
        pan(by: CGSize(width: viewSize.width / 2 - current.x, height: viewSize.height / 2 - current.y))
    }

    private var viewCenter: CGPoint { CGPoint(x: viewSize.width / 2, y: viewSize.height / 2) }

    private func apply(_ new: CanvasTransform) {
        transform = new
        pendingFit = false
        onChange?(new)
    }
}
