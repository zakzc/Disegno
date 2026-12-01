import SwiftUI

/// What the New Diagram sheet hands back: a blank canvas or one of the templates.
enum NewDiagramChoice: Sendable {
    case blank
    case template(DiagramTemplate)
}

/// Blank canvas, or a starter diagram (flowchart, org chart, ER, class diagram, mind map, kanban).
struct NewDiagramSheet: View {
    let palette: CanvasBackground
    let onChoose: (NewDiagramChoice) -> Void
    let onCancel: () -> Void

    private let templates = TemplateLibrary.builtIn()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Diagram").font(.title2.bold())
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 16)], spacing: 16) {
                    tile(title: "Blank", id: "template-blank") {
                        Image(systemName: "plus").font(.largeTitle).foregroundStyle(.secondary)
                    } action: { onChoose(.blank) }

                    ForEach(templates) { template in
                        tile(title: template.title, id: "template-\(template.id)") {
                            thumbnail(for: template)
                        } action: { onChoose(.template(template)) }
                    }
                }
                .padding(2)
            }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 640, height: 460)
    }

    private func tile<Content: View>(title: String, id: String, @ViewBuilder content: () -> Content, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                content()
                    .frame(maxWidth: .infinity)
                    .frame(height: 110)
                    .background(Color(hex: palette.backgroundHex), in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
                Text(title).font(.headline)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private func thumbnail(for template: DiagramTemplate) -> some View {
        if let data = ThumbnailService.png(for: template.file, palette: palette, fitting: CGSize(width: 340, height: 220)),
           let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFit().padding(6)
        } else {
            Image(systemName: "square.on.square.dashed").foregroundStyle(.secondary)
        }
    }
}
