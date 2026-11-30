import Foundation
import Observation
import SwiftData

/// An open diagram: the parsed file, the current page, and autosave back to the library.
/// Edits mark the session dirty and are written after a short pause, and always on `flush()`
/// (leaving the editor, quitting).
@MainActor
@Observable
final class DiagramSession {
    let diagram: Diagram
    private(set) var file: DiagramFile
    private(set) var currentPageID: String
    private(set) var hasUnsavedChanges = false
    /// The last autosave failure, if any, so the UI can show it.
    private(set) var saveError: Error?

    @ObservationIgnored private let store: DiagramStore
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(diagram: Diagram, store: DiagramStore, debounce: Duration = .milliseconds(600)) throws {
        let result = try DrawioReader.read(Data(diagram.xml.utf8))
        self.diagram = diagram
        self.store = store
        self.debounce = debounce
        self.file = result.file
        let saved = diagram.currentPageID
        self.currentPageID = result.file.pages.first { $0.id == saved }?.id ?? result.file.pages[0].id
    }

    var currentPage: DiagramPage {
        file.pages.first { $0.id == currentPageID } ?? file.pages.first ?? DiagramFile.blank().pages[0]
    }

    // MARK: Editing

    func edit(_ change: (inout DiagramFile) -> Void) {
        change(&file)
        hasUnsavedChanges = true
        scheduleSave()
    }

    func select(page id: String) {
        guard file.pages.contains(where: { $0.id == id }) else { return }
        currentPageID = id
        diagram.currentPageID = id
    }

    @discardableResult
    func addPage() -> String {
        var id = ""
        edit { id = $0.addPage() }
        select(page: id)
        return id
    }

    func renamePage(_ id: String, to name: String) {
        edit { _ = $0.renamePage(id, to: name) }
    }

    func duplicatePage(_ id: String) {
        var copy: String?
        edit { copy = $0.duplicatePage(id) }
        if let copy { select(page: copy) }
    }

    func deletePage(_ id: String) {
        let next = file.pageID(afterRemoving: id)
        var removed = false
        edit { removed = $0.deletePage(id) }
        if removed, currentPageID == id, let next { select(page: next) }
    }

    func movePage(_ id: String, to index: Int) {
        edit { _ = $0.movePage(id, to: index) }
    }

    // MARK: View state

    func saveView(_ transform: CanvasTransform) {
        diagram.savedView = transform
        persistContext()
    }

    var background: CanvasBackground {
        get { diagram.canvasBackground }
        set {
            diagram.canvasBackground = newValue
            persistContext()
        }
    }

    var showsGrid: Bool {
        get { diagram.showsGrid }
        set {
            diagram.showsGrid = newValue
            persistContext()
        }
    }

    // MARK: Saving

    func flush() throws {
        saveTask?.cancel()
        saveTask = nil
        guard hasUnsavedChanges else { return }
        try store.update(diagram, file: file)
        hasUnsavedChanges = false
        saveError = nil
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self else { return }
            do {
                try self.flush()
            } catch {
                self.saveError = error
            }
        }
    }

    private func persistContext() {
        do {
            try store.context.save()
        } catch {
            saveError = error
        }
    }
}
