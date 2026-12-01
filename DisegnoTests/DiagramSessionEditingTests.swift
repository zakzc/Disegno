import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct DiagramSessionEditingTests {
    private func make() throws -> (DiagramSession, UndoManager) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Diagram.self, configurations: configuration)
        let store = DiagramStore(context: ModelContext(container))
        var file = DiagramFile.blank(pageName: "One")
        file.pages[0].id = "p0"
        let session = try DiagramSession(diagram: try store.create(title: "T", file: file), store: store, debounce: .seconds(60))
        let undo = UndoManager()
        undo.groupsByEvent = false   // tests have no run loop; only the session's own groups should count
        session.undoManager = undo
        return (session, undo)
    }

    private func box(_ id: String, x: Double = 0) -> Cell {
        Cell(id: id, parent: "1", kind: .vertex, geometry: Geometry(x: x, y: 0, width: 10, height: 10))
    }

    private func cells(_ session: DiagramSession) -> Set<String> { Set(session.currentPage.model.cells.keys) }

    @Test func performChangesTheModelAndUndoRedoReverseIt() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add Shape")
        #expect(cells(session).contains("a"))
        #expect(undo.undoActionName == "Add Shape")
        undo.undo()
        #expect(!cells(session).contains("a"))
        #expect(undo.canRedo)
        undo.redo()
        #expect(cells(session).contains("a"))
    }

    @Test func aGestureIsOneUndoStep() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        session.beginGesture()
        for x in stride(from: 1.0, through: 30, by: 1) {
            try session.apply(.setGeometry("a", Geometry(x: x, y: 0, width: 10, height: 10)))
        }
        session.endGesture(actionName: "Move")
        #expect(session.currentPage.model.cells["a"]?.geometry?.x == 30)
        undo.undo()
        #expect(session.currentPage.model.cells["a"]?.geometry?.x == 0)
        #expect(cells(session).contains("a"))   // the add is a separate step
        undo.undo()
        #expect(!cells(session).contains("a"))
    }

    @Test func twoSeparateEditsAreTwoUndoSteps() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add A")
        try session.perform(.add(box("b")), actionName: "Add B")
        undo.undo()
        #expect(cells(session).contains("a") && !cells(session).contains("b"))
    }

    @Test func aGestureWithNoChangesRegistersNothing() throws {
        let (session, undo) = try make()
        session.beginGesture()
        session.endGesture(actionName: "Nothing")
        #expect(!undo.canUndo)
    }

    @Test func aFailedOperationThrowsAndLeavesNoUndoStep() throws {
        let (session, undo) = try make()
        #expect(throws: ModelError.self) { try session.perform(.remove("missing"), actionName: "Delete") }
        #expect(!undo.canUndo && !session.hasUnsavedChanges)
    }

    @Test func undoReachesTheRightPageEvenAfterSwitching() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        let second = session.addPage()
        #expect(session.currentPage.id == second)
        undo.undo()   // undoes the add on page p0, not the page creation (which is not undoable here)
        let firstPage = try #require(session.file.pages.first { $0.id == "p0" })
        #expect(firstPage.model.cells["a"] == nil)
    }

    @Test func selectionLosesCellsThatNoLongerExist() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        session.selection = ["a"]
        undo.undo()
        #expect(session.selection.isEmpty)
        undo.redo()
        #expect(session.selection.isEmpty)   // selection is not restored by redo
    }

    @Test func editsMarkTheSessionForAutosave() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        #expect(session.hasUnsavedChanges)
        try session.flush()
        undo.undo()
        #expect(session.hasUnsavedChanges)
    }

    @Test func changingPagesClearsTheSelection() throws {
        let (session, _) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        session.selection = ["a"]
        session.addPage()
        #expect(session.selection.isEmpty)
    }

    @Test func undoAndRedoHelpersCallTheUndoManager() throws {
        let (session, _) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        #expect(session.canUndo && !session.canRedo)
        session.undo()
        #expect(!session.canUndo && session.canRedo)
        session.redo()
        #expect(cells(session).contains("a"))
    }

    @Test func cancellingAGestureRestoresTheModelAndLeavesNoUndoStep() throws {
        let (session, undo) = try make()
        try session.perform(.add(box("a")), actionName: "Add")
        session.beginGesture()
        try session.apply(.setGeometry("a", Geometry(x: 50, y: 50, width: 10, height: 10)))
        try session.apply(.add(box("b")))
        session.cancelGesture()
        #expect(session.currentPage.model.cells["a"]?.geometry?.x == 0)
        #expect(session.currentPage.model.cells["b"] == nil)
        undo.undo()   // the only step left is the Add
        #expect(!cells(session).contains("a"))
        #expect(!undo.canUndo)
    }
}
