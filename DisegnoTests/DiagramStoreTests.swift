import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct DiagramStoreTests {
    private func makeStore() throws -> DiagramStore {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Diagram.self, configurations: configuration)
        return DiagramStore(context: ModelContext(container))
    }

    private func fetchAll(_ store: DiagramStore) throws -> [Diagram] {
        try store.context.fetch(FetchDescriptor<Diagram>())
    }

    // MARK: Model

    @Test func newDiagramHasSensibleDefaults() {
        let diagram = Diagram(title: "A", xml: "<mxfile/>", background: .sepia)
        #expect(diagram.title == "A" && diagram.xml == "<mxfile/>")
        #expect(diagram.canvasBackground == .sepia)
        #expect(diagram.showsGrid && !diagram.isFavorite && !diagram.isInTrash)
        #expect(diagram.createdAt == diagram.modifiedAt)
        #expect(diagram.savedView.isUntouched)
        #expect(diagram.sourceBookmark == nil && diagram.sourceFileName == nil && diagram.currentPageID == nil)
    }

    @Test func unknownStoredBackgroundFallsBackToLight() {
        let diagram = Diagram(title: "A", xml: "")
        diagram.canvasBackgroundRaw = "neon"
        #expect(diagram.canvasBackground == .light)
    }

    @Test func savedViewRoundTrips() {
        let diagram = Diagram(title: "A", xml: "")
        diagram.savedView = CanvasTransform(scale: 2.5, offset: CGPoint(x: -40, y: 12))
        #expect(diagram.zoom == 2.5 && diagram.panX == -40 && diagram.panY == 12)
        #expect(diagram.savedView == CanvasTransform(scale: 2.5, offset: CGPoint(x: -40, y: 12)))
    }

    // MARK: Blank diagrams and search text

    @Test func blankDiagramHasOneEmptyInfinitePage() throws {
        let file = DiagramFile.blank()
        #expect(file.pages.count == 1)
        #expect(file.pages[0].name == "Page-1")
        #expect(file.pages[0].model.cells["0"]?.kind == .root && file.pages[0].model.cells["1"]?.kind == .layer)
        #expect(file.pages[0].extraAttributes["page"] == "0")
        let data = try DrawioWriter.write(file, compressed: false)
        #expect(try DrawioReader.read(data).file == file)
    }

    @Test func searchTextCollectsLabelsFromAllPages() throws {
        let xml = """
        <mxfile><diagram id="a" name="Alpha"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="2" value="Hello &lt;b&gt;World&lt;/b&gt;" style="html=1;" vertex="1" parent="1"/>
        <mxCell id="3" value="plain &lt;b&gt;" vertex="1" parent="1"/></root></mxGraphModel></diagram>
        <diagram id="b" name="Beta"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <object label="Server" id="4"><mxCell vertex="1" parent="1"/></object></root></mxGraphModel></diagram></mxfile>
        """
        let file = try DrawioReader.read(Data(xml.utf8)).file
        let text = file.searchableText()
        #expect(text.contains("Hello World"))
        #expect(text.contains("plain <b>"))
        #expect(text.contains("Server"))
        #expect(text.contains("Alpha") && text.contains("Beta"))
    }

    // MARK: Creating

    @Test func createAddsABlankDiagramToTheLibrary() throws {
        let store = try makeStore()
        let diagram = try store.create(title: "First", background: .dark)
        #expect(try fetchAll(store).count == 1)
        #expect(diagram.canvasBackground == .dark)
        let file = try DrawioReader.read(Data(diagram.xml.utf8)).file
        #expect(file.pages.count == 1)
    }

    @Test func thereIsNoLimitOnTheNumberOfDiagrams() throws {
        let store = try makeStore()
        for number in 1...120 { try store.create(title: "Diagram \(number)") }
        #expect(store.activeCount == 120)
    }

    @Test func createFromAFileStoresItsXMLAndLabels() throws {
        let store = try makeStore()
        var file = DiagramFile.blank()
        file.pages[0].model.cells["2"] = Cell(id: "2", parent: "1", value: .text("Needle"), kind: .vertex, geometry: Geometry(width: 10, height: 10))
        file.pages[0].model.childOrder["1"] = ["2"]
        let diagram = try store.create(title: "From file", file: file)
        #expect(diagram.labels.contains("Needle"))
        #expect(try DrawioReader.read(Data(diagram.xml.utf8)).file == file)
    }

    @Test func createGivesADiagramWithContentAThumbnail() throws {
        let store = try makeStore()
        var file = DiagramFile.blank()
        file.pages[0].model.cells["2"] = Cell(id: "2", parent: "1", kind: .vertex, geometry: Geometry(width: 80, height: 40))
        file.pages[0].model.childOrder["1"] = ["2"]
        #expect(try store.create(title: "With shape", file: file).thumbnail != nil)
        #expect(try store.create(title: "Empty").thumbnail == nil)
    }

    @Test func updateRewritesXMLLabelsAndModifiedDate() throws {
        let store = try makeStore()
        let diagram = try store.create(title: "A")
        let before = diagram.modifiedAt
        var file = DiagramFile.blank()
        file.pages[0].name = "Renamed"
        try store.update(diagram, file: file, now: before.addingTimeInterval(60))
        #expect(diagram.xml.contains("Renamed"))
        #expect(diagram.labels.contains("Renamed"))
        #expect(diagram.modifiedAt == before.addingTimeInterval(60))
    }

    @Test func duplicateCopiesContentAndRenames() throws {
        let store = try makeStore()
        let original = try store.create(title: "Original", background: .solarized)
        original.isFavorite = true
        original.showsGrid = false
        let copy = try store.duplicate(original)
        #expect(copy.title == "Original copy")
        #expect(copy.xml == original.xml && copy.labels == original.labels)
        #expect(copy.id != original.id)
        #expect(copy.canvasBackground == .solarized && !copy.showsGrid)
        #expect(!copy.isFavorite)
        #expect(copy.sourceBookmark == nil)
    }

    // MARK: Editing

    @Test func renameTrimsAndIgnoresEmptyNames() throws {
        let store = try makeStore()
        let diagram = try store.create(title: "A")
        try store.rename(diagram, to: "  New name  ")
        #expect(diagram.title == "New name")
        try store.rename(diagram, to: "   ")
        #expect(diagram.title == "New name")
    }

    @Test func favoriteToggles() throws {
        let store = try makeStore()
        let diagram = try store.create(title: "A")
        try store.toggleFavorite(diagram)
        #expect(diagram.isFavorite)
        try store.toggleFavorite(diagram)
        #expect(!diagram.isFavorite)
    }

    // MARK: Recently Deleted

    @Test func movingToTrashKeepsTheDiagramButNotAsActive() throws {
        let store = try makeStore()
        let keep = try store.create(title: "Keep")
        let gone = try store.create(title: "Gone")
        try store.moveToTrash(gone)
        #expect(gone.isInTrash && !keep.isInTrash)
        #expect(store.activeCount == 1)
        #expect(try fetchAll(store).count == 2)
    }

    @Test func restoreBringsItBack() throws {
        let store = try makeStore()
        let diagram = try store.create(title: "A")
        try store.moveToTrash(diagram)
        try store.restore(diagram)
        #expect(!diagram.isInTrash && store.activeCount == 1)
    }

    @Test func deletePermanentlyRemovesIt() throws {
        let store = try makeStore()
        let diagram = try store.create(title: "A")
        try store.deletePermanently(diagram)
        #expect(try fetchAll(store).isEmpty)
    }

    @Test func emptyTrashRemovesOnlyDeletedDiagrams() throws {
        let store = try makeStore()
        let keep = try store.create(title: "Keep")
        try store.moveToTrash(try store.create(title: "A"))
        try store.moveToTrash(try store.create(title: "B"))
        try store.emptyTrash()
        #expect(try fetchAll(store).map(\.id) == [keep.id])
    }

    @Test func purgeRemovesOnlyDiagramsDeletedMoreThan30DaysAgo() throws {
        let store = try makeStore()
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let day: TimeInterval = 24 * 60 * 60
        let old = try store.create(title: "Old")
        let recent = try store.create(title: "Recent")
        let active = try store.create(title: "Active")
        try store.moveToTrash(old, now: now.addingTimeInterval(-31 * day))
        try store.moveToTrash(recent, now: now.addingTimeInterval(-29 * day))
        try store.purgeExpired(now: now)
        let titles = Set(try fetchAll(store).map(\.title))
        #expect(titles == ["Recent", "Active"])
        _ = active
    }

    // MARK: Gallery query

    private func sample() -> [Diagram] {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let a = Diagram(title: "Banana plan", xml: "", now: now)
        a.labels = "Fruit stand"
        let b = Diagram(title: "apple chart", xml: "", now: now.addingTimeInterval(100))
        b.isFavorite = true
        b.modifiedAt = now.addingTimeInterval(500)
        let c = Diagram(title: "Cherry", xml: "", now: now.addingTimeInterval(200))
        c.modifiedAt = now.addingTimeInterval(300)
        c.deletedAt = now
        return [a, b, c]
    }

    @Test func sectionsFilterTheLibrary() {
        let items = sample()
        #expect(DiagramLibrary.items(items, section: .all).map(\.title).sorted() == ["Banana plan", "apple chart"])
        #expect(DiagramLibrary.items(items, section: .favorites).map(\.title) == ["apple chart"])
        #expect(DiagramLibrary.items(items, section: .recentlyDeleted).map(\.title) == ["Cherry"])
    }

    @Test func searchMatchesTitleAndLabelsIgnoringCase() {
        let items = sample()
        #expect(DiagramLibrary.items(items, section: .all, search: "BANANA").map(\.title) == ["Banana plan"])
        #expect(DiagramLibrary.items(items, section: .all, search: "fruit").map(\.title) == ["Banana plan"])
        #expect(DiagramLibrary.items(items, section: .all, search: "  ").count == 2)
        #expect(DiagramLibrary.items(items, section: .all, search: "zzz").isEmpty)
    }

    @Test func sortsByModifiedCreatedOrName() {
        let items = sample()
        #expect(DiagramLibrary.items(items, section: .all, sort: .modified).map(\.title) == ["apple chart", "Banana plan"])
        #expect(DiagramLibrary.items(items, section: .all, sort: .created).map(\.title) == ["apple chart", "Banana plan"])
        #expect(DiagramLibrary.items(items, section: .all, sort: .name).map(\.title) == ["apple chart", "Banana plan"])
        #expect(DiagramLibrary.items(items, section: .all, sort: .name, ascending: false).map(\.title) == ["Banana plan", "apple chart"])
    }
}
