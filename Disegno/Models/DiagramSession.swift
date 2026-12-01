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
    /// Goes up with every change to the file, so views and caches know when to redraw.
    private(set) var revision = 0
    /// The last autosave failure, if any, so the UI can show it.
    private(set) var saveError: Error?
    /// The selected cells on the current page. Selecting is not an undoable edit.
    var selection: Set<String> = []

    /// Undo and redo go through this (the window's, in the app).
    @ObservationIgnored var undoManager: UndoManager?
    @ObservationIgnored private var gesture: (pageID: String, inverses: [ModelOperation])?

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
        revision += 1
        hasUnsavedChanges = true
        scheduleSave()
    }

    func select(page id: String) {
        guard file.pages.contains(where: { $0.id == id }) else { return }
        if id != currentPageID { selection = [] }
        revision += 1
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

    // MARK: Model operations and undo

    var canUndo: Bool { undoManager?.canUndo ?? false }
    var canRedo: Bool { undoManager?.canRedo ?? false }
    func undo() { undoManager?.undo() }
    func redo() { undoManager?.redo() }

    /// One edit, one undo step.
    func perform(_ operation: ModelOperation, actionName: String) throws {
        beginGesture()
        do {
            try apply(operation)
        } catch {
            gesture = nil
            throw error
        }
        endGesture(actionName: actionName)
    }

    /// Starts a gesture (a drag, a resize…): everything applied until `endGesture` undoes as one step.
    func beginGesture() { beginGesture(on: currentPageID) }

    private func beginGesture(on pageID: String) {
        if gesture == nil { gesture = (pageID, []) }
    }

    /// Applies an operation to the page of the current gesture (or the current page, as a one-off).
    func apply(_ operation: ModelOperation) throws {
        let oneOff = gesture == nil
        if oneOff { beginGesture() }
        defer { if oneOff { endGesture(actionName: "Edit") } }
        guard let pageID = gesture?.pageID, let index = file.pages.firstIndex(where: { $0.id == pageID }) else {
            throw ModelError.unknownPage(gesture?.pageID ?? currentPageID)
        }
        let inverse = try file.pages[index].model.apply(operation)
        gesture?.inverses.append(inverse)
        revision += 1
        selection = selection.filter { currentPage.model.cells[$0] != nil }
        hasUnsavedChanges = true
        scheduleSave()
    }

    /// Abandons the gesture: everything it changed is put back and no undo step is registered.
    func cancelGesture() {
        guard let cancelled = gesture else { return }
        gesture = nil
        guard !cancelled.inverses.isEmpty, let index = file.pages.firstIndex(where: { $0.id == cancelled.pageID }) else { return }
        do {
            try file.pages[index].model.apply(.batch(cancelled.inverses.reversed()))
        } catch {
            NSLog("Disegno: could not cancel the gesture: \(error)")
        }
        revision += 1
        selection = selection.filter { currentPage.model.cells[$0] != nil }
        hasUnsavedChanges = true
        scheduleSave()
    }

    /// Ends the gesture and registers one undo step, if anything changed.
    func endGesture(actionName: String) {
        guard let finished = gesture else { return }
        gesture = nil
        guard !finished.inverses.isEmpty else { return }
        registerUndo(pageID: finished.pageID, inverse: .batch(finished.inverses.reversed()), actionName: actionName)
    }

    private func registerUndo(pageID: String, inverse: ModelOperation, actionName: String) {
        guard let undoManager else { return }
        // Group explicitly so separate edits never merge into one step; undo/redo manage their own groups.
        let grouping = !(undoManager.isUndoing || undoManager.isRedoing)
        if grouping { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated { target.replay(inverse, on: pageID, actionName: actionName) }
        }
        undoManager.setActionName(actionName)
        if grouping { undoManager.endUndoGrouping() }
    }

    /// Applies an inverse on the page it came from; its own inverse becomes the redo (or undo) step.
    private func replay(_ operation: ModelOperation, on pageID: String, actionName: String) {
        beginGesture(on: pageID)
        do {
            try apply(operation)
        } catch {
            NSLog("Disegno: could not undo \(actionName): \(error)")
        }
        endGesture(actionName: actionName)
    }

    // MARK: Page settings

    /// A page setting such as `gridSize` or `page` (page view), kept in the page's `mxGraphModel` attributes.
    func pageAttribute(_ key: String) -> String? { currentPage.extraAttributes[key] }

    func setPageAttribute(_ key: String, _ value: String?) {
        let id = currentPageID
        edit { file in
            guard let index = file.pages.firstIndex(where: { $0.id == id }) else { return }
            file.pages[index].extraAttributes[key] = value
        }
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

    var defaultVertexStyle: String? {
        get { diagram.defaultVertexStyle }
        set {
            diagram.defaultVertexStyle = newValue
            persistContext()
        }
    }

    var defaultEdgeStyle: String? {
        get { diagram.defaultEdgeStyle }
        set {
            diagram.defaultEdgeStyle = newValue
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
