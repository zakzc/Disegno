import SwiftUI

/// SwiftUI wrapper around a scrolling `CanvasNSView`.
struct CanvasView: NSViewRepresentable {
    var page: DiagramPage
    var palette: CanvasBackground

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = CanvasNSView()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let canvas = scroll.documentView as? CanvasNSView else { return }
        canvas.minimumSize = scroll.contentSize
        canvas.renderer = DiagramRenderer(page: page, palette: palette)
    }
}
