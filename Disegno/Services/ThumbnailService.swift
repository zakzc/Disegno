import AppKit

/// Renders the small picture shown on a gallery card, with the same renderer as the canvas.
enum ThumbnailService {
    /// The size of the picture on a gallery card.
    static let cardSize = CGSize(width: 480, height: 330)
    private static let padding: CGFloat = 8

    /// A PNG of the first page, scaled down (never up) to fit `box`. `nil` for an empty diagram.
    static func png(for file: DiagramFile, palette: CanvasBackground, fitting box: CGSize) -> Data? {
        guard let page = file.pages.first else { return nil }
        let renderer = DiagramRenderer(page: page, palette: palette)
        let content = renderer.contentBounds()
        guard content.width > 0 || content.height > 0, box.width > 0, box.height > 0 else { return nil }
        // The padding is in diagram units (see `bitmap`), so it is part of the area being scaled.
        let scale = min(box.width / (content.width + 2 * padding), box.height / (content.height + 2 * padding), 1)
        guard scale > 0, let bitmap = renderer.bitmap(scale: scale, padding: padding) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
}
