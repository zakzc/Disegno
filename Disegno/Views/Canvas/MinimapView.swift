import AppKit
import SwiftUI

/// A small floating picture of the whole diagram with the part on screen outlined; drag to move the view.
struct MinimapView: View {
    static let panelSize = CGSize(width: 200, height: 130)

    let session: DiagramSession
    let canvas: CanvasViewModel
    let palette: CanvasBackground

    @State private var content = CGRect.zero
    @State private var picture: NSImage?

    private var geometry: MinimapGeometry { MinimapGeometry(content: content, panel: Self.panelSize) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let picture {
                let frame = geometry.panelRect(for: content)
                Image(nsImage: picture)
                    .resizable()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityHidden(true)
            }
            let viewport = geometry.panelRect(for: canvas.visibleDiagramRect)
            Rectangle()
                .strokeBorder(Color.accentColor, lineWidth: 1.5)
                .background(Color.accentColor.opacity(0.12))
                .frame(width: max(viewport.width, 2), height: max(viewport.height, 2))
                .offset(x: viewport.minX, y: viewport.minY)
        }
        .frame(width: Self.panelSize.width, height: Self.panelSize.height, alignment: .topLeading)
        .clipShape(.rect(cornerRadius: 12))
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).onChanged { canvas.center(on: geometry.diagramPoint(forPanelPoint: $0.location)) })
        .background(.background.opacity(0.6), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
        .accessibilityElement()
        .accessibilityLabel("Minimap")
        .accessibilityHint("Drag to move the view over the diagram")
        .task(id: Key(revision: session.revision, page: session.currentPageID, palette: palette)) { await refresh() }
    }

    private struct Key: Equatable {
        var revision: Int
        var page: String
        var palette: CanvasBackground
    }

    /// Redraws the picture shortly after the diagram stops changing.
    private func refresh() async {
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        let renderer = DiagramRenderer(page: session.currentPage, palette: palette)
        let bounds = renderer.contentBounds()
        content = bounds
        guard !bounds.isEmpty else { picture = nil; return }
        let scale = MinimapGeometry(content: bounds, panel: Self.panelSize).scale * 2
        picture = renderer.bitmap(scale: scale, padding: 0).map { rep in
            let image = NSImage(size: rep.size)
            image.addRepresentation(rep)
            return image
        }
    }
}
