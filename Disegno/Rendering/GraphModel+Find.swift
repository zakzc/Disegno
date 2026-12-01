import AppKit
import Foundation

extension GraphModel {
    /// A cell's label as plain text (markup removed); empty when it has none.
    func plainLabel(of cell: Cell) -> String {
        guard let text = LabelRenderer.text(of: cell) else { return "" }
        guard cell.style.flag("html") else { return text }
        let font = LabelFont(name: "Helvetica", size: 12, bold: false, italic: false, underline: false, strikethrough: false)
        return HTMLLabel.attributedString(from: text, base: font, color: .black).string
    }

    /// Ids of the visible cells whose label or custom property values contain `query`, in drawing order
    /// (case and accents ignored). An empty query matches nothing.
    func find(_ query: String) -> [String] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return drawOrder().filter { id in
            guard isVisible(id), let cell = cells[id] else { return false }
            if plainLabel(of: cell).localizedStandardContains(needle) { return true }
            if case .object(_, _, let attributes) = cell.value {
                return attributes.values.contains { $0.localizedStandardContains(needle) }
            }
            return false
        }
    }
}
