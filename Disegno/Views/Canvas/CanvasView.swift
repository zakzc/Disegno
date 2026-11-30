import SwiftUI

/// SwiftUI wrapper around `CanvasNSView`.
struct CanvasView: NSViewRepresentable {
    let model: CanvasViewModel
    let page: DiagramPage
    let palette: CanvasBackground
    let showsGrid: Bool

    final class Coordinator {
        var page: DiagramPage?
        var palette: CanvasBackground?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> CanvasNSView {
        let view = CanvasNSView()
        view.onZoom = { [model] factor, anchor in model.zoom(by: factor, around: anchor) }
        view.onPan = { [model] delta in model.pan(by: delta) }
        view.onSizeChange = { [model] size in model.viewSize = size }
        return view
    }

    func updateNSView(_ view: CanvasNSView, context: Context) {
        // The renderer is rebuilt only when the page or palette really changed.
        if context.coordinator.page != page || context.coordinator.palette != palette {
            context.coordinator.page = page
            context.coordinator.palette = palette
            view.renderer = DiagramRenderer(page: page, palette: palette)
        }
        view.palette = palette
        view.showsGrid = showsGrid
        view.pageRect = page.pageRect
        view.gridSize = CGFloat(Double(page.extraAttributes["gridSize"] ?? "") ?? 10)
        view.transform = model.transform
    }
}
