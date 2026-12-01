import CoreGraphics

/// Find (⌘F): the matches of the query, and stepping through them.
extension CanvasController {
    /// Sets the query, selects the first match and brings it into view.
    func setFind(_ query: String) {
        findQuery = query
        findMatches = session.currentPage.model.find(query)
        findIndex = findMatches.isEmpty ? nil : 0
        showCurrentMatch()
    }

    func findNext() { stepFind(1) }
    func findPrevious() { stepFind(-1) }

    func closeFind() {
        showsFind = false
        findQuery = ""
        findMatches = []
        findIndex = nil
    }

    private func stepFind(_ delta: Int) {
        guard let index = findIndex, !findMatches.isEmpty else { return }
        findIndex = (index + delta + findMatches.count) % findMatches.count
        showCurrentMatch()
    }

    private func showCurrentMatch() {
        guard let index = findIndex, findMatches.indices.contains(index) else { return }
        let id = findMatches[index]
        session.selection = [id]
        let renderer = DiagramRenderer(page: session.currentPage, palette: palette)
        if let bounds = renderer.bounds(of: id) {
            onReveal?(bounds)
        } else if let points = renderer.route(of: id)?.points, let first = points.first {
            onReveal?(points.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) })
        }
    }
}

// MARK: Keyboard selection

extension CanvasController {
    /// Tab / ⇧Tab: selects the next or previous shape or connector in drawing order, wrapping around.
    /// Hidden and locked cells are skipped. Returns `false` when there is nothing to select.
    func selectNeighbor(forward: Bool) -> Bool {
        let model = session.currentPage.model
        let order = model.drawOrder().filter {
            model.isVisible($0) && !model.isLocked($0) && (model.cells[$0]?.kind == .vertex || model.cells[$0]?.kind == .edge)
        }
        guard !order.isEmpty else { return false }
        let current = session.selection.count == 1 ? session.selection.first.flatMap { order.firstIndex(of: $0) } : nil
        let next: Int
        if let current {
            next = (current + (forward ? 1 : -1) + order.count) % order.count
        } else {
            next = forward ? 0 : order.count - 1
        }
        session.selection = [order[next]]
        let renderer = DiagramRenderer(page: session.currentPage, palette: palette)
        if let bounds = renderer.bounds(of: order[next]) { onReveal?(bounds) }
        return true
    }
}
