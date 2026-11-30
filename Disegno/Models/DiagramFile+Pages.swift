import CoreGraphics
import Foundation

extension DiagramFile {
    /// Adds a blank page at the end and returns its id.
    @discardableResult
    mutating func addPage(name: String? = nil) -> String {
        var page = DiagramFile.blank(pageName: name ?? nextPageName()).pages[0]
        page.id = uniquePageID()
        pages.append(page)
        return page.id
    }

    @discardableResult
    mutating func renamePage(_ id: String, to name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = pages.firstIndex(where: { $0.id == id }) else { return false }
        pages[index].name = trimmed
        return true
    }

    /// Copies a page right after the original and returns the copy's id.
    @discardableResult
    mutating func duplicatePage(_ id: String) -> String? {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return nil }
        var copy = pages[index]
        copy.id = uniquePageID()
        copy.name = uniqueName("\(copy.name) copy")
        pages.insert(copy, at: index + 1)
        return copy.id
    }

    /// Removes a page; the last page can never be removed.
    @discardableResult
    mutating func deletePage(_ id: String) -> Bool {
        guard pages.count > 1, let index = pages.firstIndex(where: { $0.id == id }) else { return false }
        pages.remove(at: index)
        return true
    }

    /// Moves a page so it ends up at `index` in the final order.
    @discardableResult
    mutating func movePage(_ id: String, to index: Int) -> Bool {
        guard let from = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index) else { return false }
        let page = pages.remove(at: from)
        pages.insert(page, at: index)
        return true
    }

    /// The page to show after `id` is removed: the next one, else the previous one.
    func pageID(afterRemoving id: String) -> String? {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return nil }
        if pages.indices.contains(index + 1) { return pages[index + 1].id }
        return index > 0 ? pages[index - 1].id : nil
    }

    // MARK: Names and ids

    private func nextPageName() -> String {
        var number = pages.count + 1
        while pages.contains(where: { $0.name == "Page-\(number)" }) { number += 1 }
        return "Page-\(number)"
    }

    private func uniqueName(_ base: String) -> String {
        guard pages.contains(where: { $0.name == base }) else { return base }
        var number = 2
        while pages.contains(where: { $0.name == "\(base) \(number)" }) { number += 1 }
        return "\(base) \(number)"
    }

    private func uniquePageID() -> String {
        var id = DiagramFile.randomPageID()
        while pages.contains(where: { $0.id == id }) { id = DiagramFile.randomPageID() }
        return id
    }
}

extension DiagramPage {
    /// The printable page, when page view is on (`page="1"`); `nil` for the infinite canvas.
    var pageRect: CGRect? {
        guard extraAttributes["page"] == "1" else { return nil }
        func value(_ key: String, fallback: Double) -> Double {
            guard let text = extraAttributes[key], let number = Double(text), number.isFinite, number > 0 else { return fallback }
            return number
        }
        let scale = value("pageScale", fallback: 1)
        return CGRect(x: 0, y: 0, width: value("pageWidth", fallback: 827) * scale, height: value("pageHeight", fallback: 1169) * scale)
    }
}
