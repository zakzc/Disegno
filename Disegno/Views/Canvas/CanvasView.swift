import SwiftUI

/// SwiftUI wrapper around `CanvasNSView`.
struct CanvasView: NSViewRepresentable {
    let model: CanvasViewModel
    let controller: CanvasController
    let showsGrid: Bool
    let onDropItem: (String, CGPoint) -> Bool

    func makeNSView(context: Context) -> CanvasNSView {
        let view = CanvasNSView()
        view.onZoom = { [model] factor, anchor in model.zoom(by: factor, around: anchor) }
        view.onPan = { [model] delta in model.pan(by: delta) }
        view.onSizeChange = { [model] size in model.viewSize = size }
        view.onDropItem = onDropItem
        return view
    }

    func updateNSView(_ view: CanvasNSView, context: Context) {
        let session = controller.session
        // Reading these registers them: the canvas redraws when any of them changes.
        _ = session.revision
        _ = session.selection
        _ = controller.rubberBand
        _ = controller.guides

        view.onDropItem = onDropItem
        view.controller = controller
        _ = controller.hoverCell
        _ = controller.hoverArrow
        _ = controller.connectionPreview
        controller.scale = model.transform.scale
        view.palette = controller.palette
        view.showsGrid = showsGrid
        view.pageRect = session.currentPage.pageRect
        view.gridSize = controller.gridSize
        view.transform = model.transform
        view.editingLabel = controller.editingLabel
        view.needsDisplay = true
    }
}
