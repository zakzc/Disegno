import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct CanvasFormatTests {
    /// Layer 1 (Back): A (0,0,100,50), B (200,0,100,50), C (400,0,100,50). Layer L2 (Front): D (0,200,100,50).
    private func make() throws -> (CanvasController, DiagramSession, UndoManager) {
        let xml = """
        <mxfile><diagram id="p" name="P"><mxGraphModel gridSize="10" grid="1"><root><mxCell id="0"/><mxCell id="1" value="Back" parent="0"/><mxCell id="L2" value="Front" parent="0"/>
        <mxCell id="A" style="fillColor=#ff0000;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="B" style="fillColor=#ff0000;" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="C" vertex="1" parent="1"><mxGeometry x="400" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="D" vertex="1" parent="L2"><mxGeometry x="0" y="200" width="100" height="50" as="geometry"/></mxCell>
        </root></mxGraphModel></diagram></mxfile>
        """
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Diagram.self, configurations: configuration)
        let store = DiagramStore(context: ModelContext(container))
        let session = try DiagramSession(diagram: try store.create(title: "T", file: try DrawioReader.read(Data(xml.utf8)).file), store: store, debounce: .seconds(60))
        let undo = UndoManager()
        undo.groupsByEvent = false
        session.undoManager = undo
        return (CanvasController(session: session, palette: .light), session, undo)
    }

    private func cell(_ s: DiagramSession, _ id: String) -> Cell? { s.currentPage.model.cells[id] }

    // MARK: Format

    @Test func formattingTheSelectionIsOneUndoStep() throws {
        let (c, s, undo) = try make()
        s.selection = ["A", "B"]
        c.setStyle("strokeColor", "#00ff00")
        #expect(cell(s, "A")?.style["strokeColor"] == "#00ff00" && cell(s, "B")?.style["strokeColor"] == "#00ff00")
        undo.undo()
        #expect(cell(s, "A")?.style["strokeColor"] == nil && cell(s, "B")?.style["strokeColor"] == nil)
    }

    @Test func theInspectorReadsMixedValues() throws {
        let (c, s, _) = try make()
        s.selection = ["A", "B"]
        #expect(c.styleValue("fillColor") == .value("#ff0000"))
        s.selection = ["A", "C"]
        #expect(c.styleValue("fillColor") == .mixed)
        s.selection = []
        #expect(c.styleValue("fillColor") == .unset)
    }

    @Test func editingTheRawStyleOfOneShape() throws {
        let (c, s, _) = try make()
        s.selection = ["A"]
        c.setRawStyle("ellipse;fillColor=#000000;")
        #expect(cell(s, "A")?.style.serialized() == "ellipse;fillColor=#000000;")
        s.selection = ["A", "B"]
        #expect(c.rawStyle == nil)
    }

    // MARK: Arrange

    @Test func alignAndDistributeGoThroughTheController() throws {
        let (c, s, undo) = try make()
        s.selection = ["A", "B", "C"]
        c.align(.right)
        #expect(s.currentPage.model.absoluteBounds(of: "A")?.maxX == 500)
        undo.undo()
        #expect(s.currentPage.model.absoluteBounds(of: "A")?.maxX == 100)
        c.distribute(.horizontal)
        #expect(s.currentPage.model.absoluteBounds(of: "B")?.minX == 200)
    }

    @Test func groupSelectsTheNewGroupAndUngroupSelectsTheChildren() throws {
        let (c, s, undo) = try make()
        s.selection = ["A", "B"]
        c.group()
        let group = try #require(s.selection.first)
        #expect(s.selection.count == 1 && cell(s, "A")?.parent == group)
        c.ungroup()
        #expect(s.selection == ["A", "B"] && cell(s, group) == nil)
        undo.undo()
        #expect(cell(s, group) != nil)
        undo.undo()
        #expect(cell(s, group) == nil && cell(s, "A")?.parent == "1")
    }

    // MARK: Layers

    @Test func lockedLayersCannotBeSelectedOrHit() throws {
        let (c, s, _) = try make()
        c.mouseDown(at: CGPoint(x: 50, y: 225), modifiers: [], clickCount: 1)
        c.mouseUp(at: CGPoint(x: 50, y: 225))
        #expect(s.selection == ["D"])
        c.setLayerLocked("L2", true)
        c.selectAll()
        #expect(!s.selection.contains("D"))
        c.mouseDown(at: CGPoint(x: 50, y: 225), modifiers: [], clickCount: 1)
        c.mouseUp(at: CGPoint(x: 50, y: 225))
        #expect(s.selection.isEmpty)
    }

    @Test func hiddenLayersDisappearFromSelection() throws {
        let (c, s, undo) = try make()
        s.selection = ["D"]
        c.setLayerVisible("L2", false)
        #expect(s.selection.isEmpty)
        c.selectAll()
        #expect(!s.selection.contains("D"))
        undo.undo()
        #expect(cell(s, "L2")?.visible == true)
    }

    @Test func newShapesLandOnTheActiveLayer() throws {
        let (c, s, _) = try make()
        let rectangle = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.title == "Rectangle" })
        c.activeLayerID = "L2"
        c.insert(rectangle, at: CGPoint(x: 700, y: 700))
        let id = try #require(s.selection.first)
        #expect(cell(s, id)?.parent == "L2")
        c.setLayerLocked("L2", true)
        c.insert(rectangle, at: CGPoint(x: 800, y: 800))
        let other = try #require(s.selection.first)
        #expect(cell(s, other)?.parent == "1")
    }

    @Test func movingTheSelectionToAnotherLayer() throws {
        let (c, s, undo) = try make()
        s.selection = ["A"]
        c.moveSelection(toLayer: "L2")
        #expect(cell(s, "A")?.parent == "L2")
        undo.undo()
        #expect(cell(s, "A")?.parent == "1")
    }

    @Test func addingRenamingAndDeletingLayers() throws {
        let (c, s, undo) = try make()
        let id = try #require(c.addLayer(named: "Ideas"))
        #expect(LayerCommands.layers(in: s.currentPage.model).last == id && c.activeLayerID == id)
        c.renameLayer(id, to: "Notes")
        #expect(LayerCommands.name(of: id, in: s.currentPage.model) == "Notes")
        c.deleteLayer(id)
        #expect(cell(s, id) == nil)
        undo.undo()
        #expect(cell(s, id) != nil)
    }

    // MARK: Diagram settings

    @Test func gridSizeAndPageViewAreStoredOnThePage() throws {
        let (c, s, _) = try make()
        s.setPageAttribute("gridSize", "20")
        #expect(c.gridSize == 20 && s.pageAttribute("gridSize") == "20")
        s.setPageAttribute("page", "1")
        #expect(s.pageAttribute("page") == "1")
        s.setPageAttribute("page", nil)
        #expect(s.pageAttribute("page") == nil)
    }

    @Test func inspectorRequestsAreKeptUntilHandled() throws {
        let (c, _, _) = try make()
        c.request = .editStyle
        #expect(c.request == .editStyle)
    }

    // MARK: My Presets

    @Test func savingTheSelectionAsAPreset() throws {
        let (c, s, _) = try make()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("p-\(UUID().uuidString)")
        let store = UserPresetStore(directory: folder)
        s.selection = ["A", "B"]
        let saved = try #require(try c.saveSelectionAsPreset(named: "Pair", in: store))
        #expect(store.presets().map(\.title) == ["Pair"])
        // The snippet inserts like a paste.
        let item = LibraryItem(id: saved.id, title: saved.title, kind: .preset, xml: saved.xml)
        let before = s.currentPage.model.cells.count
        c.insert(item, at: CGPoint(x: 900, y: 900))
        #expect(s.currentPage.model.cells.count == before + 2)
    }

    @Test func savingNothingAsAPresetDoesNothing() throws {
        let (c, s, _) = try make()
        s.selection = []
        let store = UserPresetStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("p-\(UUID().uuidString)"))
        #expect(try c.saveSelectionAsPreset(named: "None", in: store) == nil)
    }
}
