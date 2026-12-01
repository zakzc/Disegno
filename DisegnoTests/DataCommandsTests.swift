import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct DataCommandsTests {
    private func make() throws -> (CanvasController, DiagramSession, UndoManager) {
        let xml = """
        <mxfile><diagram id="p" name="P"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="A" value="Plain" vertex="1" parent="1"><mxGeometry width="100" height="50" as="geometry"/></mxCell>
        <object id="B" label="Server" owner="ops" zone="eu"><mxCell vertex="1" parent="1"><mxGeometry x="200" width="100" height="50" as="geometry"/></mxCell></object>
        </root></mxGraphModel></diagram></mxfile>
        """
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let session = try DiagramSession(diagram: try store.create(title: "T", file: try DrawioReader.read(Data(xml.utf8)).file), store: store, debounce: .seconds(60))
        let undo = UndoManager()
        undo.groupsByEvent = false
        session.undoManager = undo
        return (CanvasController(session: session, palette: .light), session, undo)
    }

    private func value(_ s: DiagramSession, _ id: String) -> CellValue? { s.currentPage.model.cells[id]?.value }

    @Test func propertiesAreListedByName() throws {
        let (c, s, _) = try make()
        s.selection = ["B"]
        #expect(c.dataProperties == [DataProperty(key: "owner", value: "ops"), DataProperty(key: "zone", value: "eu")])
        s.selection = ["A"]
        #expect(c.dataProperties == [])
        s.selection = ["A", "B"]
        #expect(c.dataProperties == nil)   // one cell at a time
    }

    @Test func addingAPropertyToAPlainCellWrapsItAndKeepsTheLabel() throws {
        let (c, s, undo) = try make()
        s.selection = ["A"]
        c.setData([DataProperty(key: "owner", value: "me")])
        #expect(value(s, "A") == .object(tag: "object", label: "Plain", attributes: ["owner": "me"]))
        undo.undo()
        #expect(value(s, "A") == .text("Plain"))
    }

    @Test func removingEveryPropertyUnwrapsTheCell() throws {
        let (c, s, _) = try make()
        s.selection = ["B"]
        c.setData([])
        #expect(value(s, "B") == .text("Server"))
    }

    @Test func editingKeepsTheLabelAndTheWrapperTag() throws {
        let (c, s, _) = try make()
        s.selection = ["B"]
        c.setData([DataProperty(key: "owner", value: "dev"), DataProperty(key: "tier", value: "1")])
        #expect(value(s, "B") == .object(tag: "object", label: "Server", attributes: ["owner": "dev", "tier": "1"]))
    }

    @Test func badNamesAreDroppedAndTheLastDuplicateWins() {
        let operation = DataCommands.setProperties(
            [DataProperty(key: "id", value: "x"), DataProperty(key: "label", value: "x"), DataProperty(key: "a b", value: "x"),
             DataProperty(key: "1st", value: "x"), DataProperty(key: "", value: "x"), DataProperty(key: "<x>", value: "x"),
             DataProperty(key: "ok", value: "1"), DataProperty(key: "ok", value: "2"), DataProperty(key: "xmlns", value: "x")],
            for: "A", label: "L", tag: "object"
        )
        #expect(operation == .setValue("A", .object(tag: "object", label: "L", attributes: ["ok": "2"])))
    }

    @Test func theDataSurvivesSaveAndReload() throws {
        let (c, s, _) = try make()
        s.selection = ["A"]
        c.setData([DataProperty(key: "note", value: "a \"quoted\" <b> & more")])
        let xml = try DrawioWriter.write(s.file, compressed: false)
        let back = try DrawioReader.read(xml).file
        #expect(back.pages[0].model.cells["A"]?.value == .object(tag: "object", label: "Plain", attributes: ["note": "a \"quoted\" <b> & more"]))
    }
}
