import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct ClaudeToolsTests {
    static let twoShapes = #"<mxfile><diagram id="p" name="Main"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" value="Start" vertex="1" parent="1"><mxGeometry x="10" y="20" width="80" height="40" as="geometry"/></mxCell><mxCell id="b" value="End" vertex="1" parent="1"><mxGeometry x="200" y="20" width="80" height="40" as="geometry"/></mxCell></root></mxGraphModel></diagram></mxfile>"#

    struct Rig {
        let tools: ClaudeTools
        let store: DiagramStore
        let sessions: OpenSessions
        let opened: Box
    }
    final class Box { var diagrams: [Diagram] = [] }

    private func make() throws -> Rig {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let sessions = OpenSessions()
        let box = Box()
        let preset = Preset(id: "preset-postit-yellow", title: "Post-it", xml: #"<mxfile><diagram id="x" name="Post-it"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="n" value="Note" style="shape=note;" vertex="1" parent="1"><mxGeometry width="100" height="100" as="geometry"/></mxCell></root></mxGraphModel></diagram></mxfile>"#, insertsBehind: false)
        let tools = ClaudeTools(store: store, sessions: sessions, presets: [preset]) { box.diagrams.append($0) }
        return Rig(tools: tools, store: store, sessions: sessions, opened: box)
    }

    private func json(_ output: ToolOutput) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(output.text.utf8)) as? [String: Any])
    }

    @discardableResult
    private func create(_ rig: Rig, xml: String = ClaudeToolsTests.twoShapes, title: String = "Flow") throws -> String {
        let result = try json(try rig.tools.call("create_diagram", ["title": title, "xml": xml]))
        return try #require(result["id"] as? String)
    }

    private func diagram(_ rig: Rig, _ id: String) throws -> Diagram {
        try #require(try rig.store.context.fetch(FetchDescriptor<Diagram>()).first { $0.id.uuidString == id })
    }

    // MARK: Creating and listing

    @Test func createMakesAClaudeDiagramWithItsPages() throws {
        let rig = try make()
        let id = try create(rig)
        let made = try diagram(rig, id)
        #expect(made.createdByClaude && made.title == "Flow")
        let file = try DrawioReader.read(Data(made.xml.utf8)).file
        #expect(file.pages.first?.model.cells["a"] != nil)
    }

    @Test func createRejectsBadInputAndChangesNothing() throws {
        let rig = try make()
        #expect(throws: ClaudeError.self) { try rig.tools.call("create_diagram", ["title": "T", "xml": "not xml <"]) }
        #expect(throws: ClaudeError.self) { try rig.tools.call("create_diagram", ["title": "T"]) }
        #expect(throws: ClaudeError.self) { try rig.tools.call("create_diagram", ["xml": Self.twoShapes]) }
        #expect(throws: ClaudeError.self) { try rig.tools.call("create_diagram", ["title": "T", "xml": #"<!DOCTYPE x [<!ENTITY e SYSTEM "file:///etc/passwd">]><mxfile><diagram id="p"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" value="&e;" vertex="1" parent="1"/></root></mxGraphModel></diagram></mxfile>"#]) }
        #expect(try rig.store.context.fetchCount(FetchDescriptor<Diagram>()) == 0)
    }

    @Test func tooManyCellsAreRefused() throws {
        let rig = try make()
        let cells = (0..<2001).map { #"<mxCell id="c\#($0)" vertex="1" parent="1"><mxGeometry width="10" height="10" as="geometry"/></mxCell>"# }.joined()
        let xml = #"<mxfile><diagram id="p" name="P"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>"# + cells + "</root></mxGraphModel></diagram></mxfile>"
        #expect(throws: ClaudeError.self) { try rig.tools.call("create_diagram", ["title": "Big", "xml": xml]) }
        #expect(try rig.store.context.fetchCount(FetchDescriptor<Diagram>()) == 0)
    }

    @Test func listShowsOnlyClaudesDiagrams() throws {
        let rig = try make()
        _ = try rig.store.create(title: "Mine")
        let id = try create(rig)
        let trashed = try rig.store.create(title: "Gone")
        trashed.createdByClaude = true
        try rig.store.moveToTrash(trashed)
        let list = try json(try rig.tools.call("list_diagrams", [:]))
        let items = try #require(list["diagrams"] as? [[String: Any]])
        #expect(items.map { $0["id"] as? String } == [id])
    }

    // MARK: Provenance and deletion

    @Test func claudeCannotSeeOrTouchOtherDiagrams() throws {
        let rig = try make()
        let mine = try rig.store.create(title: "Mine", file: try DrawioReader.read(Data(Self.twoShapes.utf8)).file)
        let id = mine.id.uuidString
        let before = mine.xml
        for (tool, args) in [("get_diagram", ["id": id]), ("open_diagram", ["id": id]), ("export_png", ["id": id]),
                             ("update_diagram", ["id": id, "operations": [["op": "remove", "id": "a"]]])] as [(String, [String: Any])] {
            #expect(throws: ClaudeError.notFound) { try rig.tools.call(tool, args) }
        }
        #expect(mine.xml == before && rig.opened.diagrams.isEmpty)
        #expect(throws: ClaudeError.notFound) { try rig.tools.call("get_diagram", ["id": "nonsense"]) }
    }

    @Test func thereIsNoToolThatDeletes() throws {
        let rig = try make()
        #expect(!ClaudeTools.toolNames.contains { $0.contains("delete") || $0.contains("remove") || $0.contains("trash") })
        #expect(throws: ClaudeError.unknownTool("delete_diagram")) { try rig.tools.call("delete_diagram", [:]) }
    }

    // MARK: Reading

    @Test func getReturnsXMLAndASummary() throws {
        let rig = try make()
        let id = try create(rig)
        let result = try json(try rig.tools.call("get_diagram", ["id": id]))
        #expect((result["xml"] as? String)?.contains("Start") == true)
        let pages = try #require(result["pages"] as? [[String: Any]])
        #expect(pages.first?["shapes"] as? Int == 2 && pages.first?["name"] as? String == "Main")
        #expect((pages.first?["labels"] as? [String]) == ["Start", "End"])
    }

    @Test func openAsksTheAppToShowIt() throws {
        let rig = try make()
        let id = try create(rig)
        _ = try rig.tools.call("open_diagram", ["id": id])
        #expect(rig.opened.diagrams.map { $0.id.uuidString } == [id])
    }

    @Test func exportGivesAPNG() throws {
        let rig = try make()
        let id = try create(rig)
        let output = try rig.tools.call("export_png", ["id": id, "scale": 1])
        let png = try #require(output.png)
        #expect(Array(png.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
    }

    // MARK: Editing

    private func cells(_ rig: Rig, _ id: String) throws -> [String: Cell] {
        try DrawioReader.read(Data(try diagram(rig, id).xml.utf8)).file.pages[0].model.cells
    }

    private let addOps: [[String: Any]] = [
        ["op": "add_vertex", "id": "c", "x": 400, "y": 20, "width": 100, "height": 50, "value": "New", "style": "rounded=1;"],
        ["op": "add_edge", "id": "e", "source": "b", "target": "c", "value": "go"],
        ["op": "set_value", "id": "a", "value": "Begin"],
    ]

    @Test func operationsEditAClosedDiagramAndSaveIt() throws {
        let rig = try make()
        let id = try create(rig)
        _ = try rig.tools.call("update_diagram", ["id": id, "operations": addOps])
        let saved = try cells(rig, id)
        #expect(saved["c"]?.geometry?.width == 100 && saved["e"]?.target == "c" && saved["e"]?.source == "b")
        #expect(saved["a"]?.value == .text("Begin"))
    }

    @Test func aCallIsOneNamedUndoStepInAnOpenEditor() throws {
        let rig = try make()
        let id = try create(rig)
        let session = try DiagramSession(diagram: try diagram(rig, id), store: rig.store, debounce: .seconds(60))
        let undo = UndoManager()
        undo.groupsByEvent = false
        session.undoManager = undo
        rig.sessions.register(session)
        _ = try rig.tools.call("update_diagram", ["id": id, "operations": addOps])
        #expect(session.currentPage.model.cells["c"] != nil && session.currentPage.model.cells["e"] != nil)
        #expect(undo.undoActionName == "Claude: Update")
        undo.undo()
        #expect(session.currentPage.model.cells["c"] == nil && session.currentPage.model.cells["e"] == nil)
        #expect(session.currentPage.model.cells["a"]?.value == .text("Start"))
        undo.redo()
        #expect(session.currentPage.model.cells["c"] != nil)
    }

    @Test func aBadOperationChangesNothing() throws {
        let rig = try make()
        let id = try create(rig)
        let before = try diagram(rig, id).xml
        let bad: [[String: Any]] = [["op": "add_vertex", "id": "z", "x": 0, "y": 0], ["op": "add_edge", "source": "nope", "target": "a"]]
        #expect(throws: ClaudeError.self) { try rig.tools.call("update_diagram", ["id": id, "operations": bad]) }
        #expect(throws: ClaudeError.self) { try rig.tools.call("update_diagram", ["id": id, "operations": [["op": "explode"]]]) }
        #expect(throws: ClaudeError.self) { try rig.tools.call("update_diagram", ["id": id, "operations": [["op": "add_vertex", "id": "a"]]]) }   // duplicate id
        #expect(throws: ClaudeError.self) { try rig.tools.call("update_diagram", ["id": id]) }
        #expect(try diagram(rig, id).xml == before)
    }

    @Test func removeSetsStyleGeometryAndMoves() throws {
        let rig = try make()
        let id = try create(rig)
        let ops: [[String: Any]] = [
            ["op": "set_style", "id": "a", "style": "fillColor=#ff0000;"],
            ["op": "set_geometry", "id": "a", "width": 200],
            ["op": "move", "id": "b", "dx": 5, "dy": 7],
            ["op": "remove", "id": "a"],
        ]
        _ = try rig.tools.call("update_diagram", ["id": id, "operations": ops])
        let saved = try cells(rig, id)
        #expect(saved["a"] == nil)
        #expect(saved["b"]?.geometry?.x == 205 && saved["b"]?.geometry?.y == 27)
    }

    @Test func xmlReplacesThePageContents() throws {
        let rig = try make()
        let id = try create(rig)
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="q" value="Only" vertex="1" parent="1"><mxGeometry width="50" height="50" as="geometry"/></mxCell></root></mxGraphModel>"#
        _ = try rig.tools.call("update_diagram", ["id": id, "xml": xml])
        let saved = try cells(rig, id)
        #expect(saved.values.contains { $0.value == .text("Only") } && saved["a"] == nil && saved["b"] == nil)
    }

    @Test func addXMLInsertsAFragmentKeepingTheRest() throws {
        let rig = try make()
        let id = try create(rig)
        let fragment = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="q" value="Extra" vertex="1" parent="1"><mxGeometry width="50" height="50" as="geometry"/></mxCell></root></mxGraphModel>"#
        _ = try rig.tools.call("update_diagram", ["id": id, "operations": [["op": "add_xml", "xml": fragment, "x": 300, "y": 300]]])
        let saved = try cells(rig, id)
        #expect(saved.count == 5 && saved["a"] != nil)   // root, layer, a, b + one pasted copy (with a new id)
        #expect(saved.values.contains { $0.value == .text("Extra") })
    }

    // MARK: Presets

    @Test func presetsAreListedAndInserted() throws {
        let rig = try make()
        let id = try create(rig)
        let list = try json(try rig.tools.call("list_presets", [:]))
        let items = try #require(list["presets"] as? [[String: Any]])
        #expect(items.first?["id"] as? String == "preset-postit-yellow")
        _ = try rig.tools.call("insert_preset", ["id": id, "preset": "preset-postit-yellow", "x": 500, "y": 100])
        #expect(try cells(rig, id).values.contains { $0.value == .text("Note") })
        #expect(throws: ClaudeError.self) { try rig.tools.call("insert_preset", ["id": id, "preset": "nope"]) }
    }
}
