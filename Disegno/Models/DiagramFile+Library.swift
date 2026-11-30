import AppKit
import Foundation

extension DiagramFile {
    /// A new diagram: one empty page on an infinite canvas (`page="0"`).
    static func blank(pageName: String = "Page-1") -> DiagramFile {
        let model = GraphModel(
            cells: [
                "0": Cell(id: "0", parent: nil, kind: .root),
                "1": Cell(id: "1", parent: "0", kind: .layer),
            ],
            rootID: "0",
            childOrder: ["0": ["1"]]
        )
        let page = DiagramPage(
            id: randomPageID(), name: pageName, model: model,
            extraAttributes: [
                "page": "0", "grid": "1", "gridSize": "10", "guides": "1", "tooltips": "1", "connect": "1",
                "arrows": "1", "fold": "1", "pageScale": "1", "pageWidth": "827", "pageHeight": "1169",
                "math": "0", "shadow": "0",
            ]
        )
        return DiagramFile(pages: [page], attributes: ["host": "Disegno"])
    }

    /// A draw.io-style page id: 20 random letters and digits.
    static func randomPageID() -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<20).map { _ in alphabet.randomElement() ?? "A" })
    }

    /// Page names and cell labels as plain text (HTML tags removed), for search.
    func searchableText() -> String {
        var parts: [String] = []
        for page in pages {
            parts.append(page.name)
            for id in page.model.drawOrder() {
                guard let cell = page.model.cells[id], let text = LabelRenderer.text(of: cell) else { continue }
                if cell.style.flag("html") {
                    let font = LabelFont(name: "Helvetica", size: 12, bold: false, italic: false, underline: false, strikethrough: false)
                    parts.append(HTMLLabel.attributedString(from: text, base: font, color: .black).string)
                } else {
                    parts.append(text)
                }
            }
        }
        return parts.joined(separator: "\n")
    }
}
