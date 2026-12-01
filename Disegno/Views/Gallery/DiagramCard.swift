import SwiftUI

/// A gallery card: thumbnail, title and modified date.
struct DiagramCard: View {
    let diagram: Diagram

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            thumbnail
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .background(Color(hex: diagram.canvasBackground.backgroundHex), in: .rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
                .overlay(alignment: .topLeading) {
                    if diagram.createdByClaude {
                        Image(systemName: "sparkles").padding(6)
                            .background(.regularMaterial, in: .circle).padding(8)
                            .help("Made by Claude")
                            .accessibilityLabel("Made by Claude")
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if diagram.isFavorite {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).padding(8)
                            .accessibilityLabel("Favorite")
                    }
                }
            Text(diagram.title).font(.headline).lineLimit(1)
            Text(diagram.modifiedAt, format: .relative(presentation: .named))
                .font(.caption).foregroundStyle(.secondary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("diagramCard")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let data = diagram.thumbnail, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFit().padding(6)
        } else {
            Image(systemName: "square.on.square.dashed")
                .font(.largeTitle).foregroundStyle(.secondary)
        }
    }
}
