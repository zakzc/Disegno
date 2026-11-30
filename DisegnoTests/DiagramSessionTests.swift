import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct DiagramSessionTests {
    private func make(debounce: Duration = .milliseconds(30)) throws -> (DiagramSession, Diagram, DiagramStore) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Diagram.self, configurations: configuration)
        let store = DiagramStore(context: ModelContext(container))
        var file = DiagramFile.blank(pageName: "One")
        file.pages[0].id = "p0"
        let diagram = try store.create(title: "T", file: file)
        let session = try DiagramSession(diagram: diagram, store: store, debounce: debounce)
        return (session, diagram, store)
    }

    @Test func opensTheStoredFileOnItsSavedPage() throws {
        let (session, diagram, store) = try make()
        #expect(session.file.pages.count == 1)
        #expect(session.currentPage.id == "p0")
        diagram.currentPageID = "gone"
        let again = try DiagramSession(diagram: diagram, store: store)
        #expect(again.currentPage.id == "p0")
    }

    @Test func aBrokenStoredFileFailsToOpen() throws {
        let (_, diagram, store) = try make()
        diagram.xml = "garbage"
        #expect(throws: DrawioError.self) { try DiagramSession(diagram: diagram, store: store) }
    }

    @Test func editsAutosaveAfterTheDebounceDelay() async throws {
        let (session, diagram, _) = try make()
        let before = diagram.modifiedAt
        session.renamePage("p0", to: "Changed")
        #expect(!diagram.xml.contains("Changed"))   // not yet written
        // Wait for the debounced save, not a fixed time: the machine may be busy running other tests.
        for _ in 0..<100 where !diagram.xml.contains("Changed") {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(diagram.xml.contains("Changed"))
        #expect(diagram.modifiedAt > before)
    }

    @Test func flushWritesImmediately() throws {
        let (session, diagram, _) = try make(debounce: .seconds(60))
        session.renamePage("p0", to: "Now")
        try session.flush()
        #expect(diagram.xml.contains("Now"))
        #expect(!session.hasUnsavedChanges)
    }

    @Test func flushWithoutChangesLeavesTheDiagramAlone() throws {
        let (session, diagram, _) = try make()
        let before = diagram.modifiedAt
        try session.flush()
        #expect(diagram.modifiedAt == before)
    }

    @Test func pageOperationsFollowTheCurrentPage() throws {
        let (session, diagram, _) = try make()
        let second = session.addPage()
        #expect(session.currentPage.id == second)
        #expect(diagram.currentPageID == second)
        session.deletePage(second)
        #expect(session.currentPage.id == "p0")
        session.deletePage("p0")   // the last page stays
        #expect(session.file.pages.count == 1)
    }

    @Test func duplicateSelectsTheCopy() throws {
        let (session, _, _) = try make()
        session.duplicatePage("p0")
        #expect(session.file.pages.count == 2)
        #expect(session.currentPage.id == session.file.pages[1].id)
    }

    @Test func viewStateIsSavedOnTheDiagram() throws {
        let (session, diagram, _) = try make()
        session.saveView(CanvasTransform(scale: 2, offset: CGPoint(x: 5, y: 6)))
        #expect(diagram.savedView == CanvasTransform(scale: 2, offset: CGPoint(x: 5, y: 6)))
        session.background = .sepia
        session.showsGrid = false
        #expect(diagram.canvasBackground == .sepia && !diagram.showsGrid)
    }
}
