import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct CanvasControllerTests {
    /// A (0,0,100,50) and B (200,0,100,50) joined by edge e; group grp (0,200,100,100) holding kid (10,10,30,30).
    private func make(extra: String = "") throws -> (CanvasController, DiagramSession, UndoManager) {
        let xml = """
        <mxfile><diagram id="p" name="P"><mxGraphModel gridSize="10" grid="1"><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="A" value="A" style="fillColor=#ffffff;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="B" value="B" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="e" edge="1" parent="1" source="A" target="B"><mxGeometry relative="1" as="geometry"/></mxCell>
        <mxCell id="grp" style="group;" vertex="1" parent="1"><mxGeometry x="0" y="200" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="kid" vertex="1" parent="grp"><mxGeometry x="10" y="10" width="30" height="30" as="geometry"/></mxCell>
        \(extra)
        </root></mxGraphModel></diagram></mxfile>
        """
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Diagram.self, configurations: configuration)
        let store = DiagramStore(context: ModelContext(container))
        let file = try DrawioReader.read(Data(xml.utf8)).file
        let session = try DiagramSession(diagram: try store.create(title: "T", file: file), store: store, debounce: .seconds(60))
        let undo = UndoManager()
        undo.groupsByEvent = false
        session.undoManager = undo
        let controller = CanvasController(session: session, palette: .light)
        return (controller, session, undo)
    }

    private func geometry(_ session: DiagramSession, _ id: String) -> Geometry? { session.currentPage.model.cells[id]?.geometry }

    private func click(_ c: CanvasController, _ x: CGFloat, _ y: CGFloat, _ mods: InputModifiers = [], count: Int = 1) {
        c.mouseDown(at: CGPoint(x: x, y: y), modifiers: mods, clickCount: count)
        c.mouseUp(at: CGPoint(x: x, y: y))
    }

    private func drag(_ c: CanvasController, from: CGPoint, to: CGPoint, _ mods: InputModifiers = [], release: Bool = true) {
        c.mouseDown(at: from, modifiers: mods, clickCount: 1)
        c.mouseDragged(to: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2), modifiers: mods)
        c.mouseDragged(to: to, modifiers: mods)
        if release { c.mouseUp(at: to) }
    }

    // MARK: Selecting

    @Test func clickingAShapeSelectsIt() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        #expect(s.selection == ["A"])
        click(c, 250, 25)
        #expect(s.selection == ["B"])
        click(c, 50, 25)
        #expect(s.selection == ["A"])
    }

    @Test func clickingNothingClearsTheSelection() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        click(c, 700, 700)
        #expect(s.selection.isEmpty)
    }

    @Test func shiftAndCommandClickToggle() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        click(c, 250, 25, .shift)
        #expect(s.selection == ["A", "B"])
        click(c, 50, 25, .command)
        #expect(s.selection == ["B"])
    }

    @Test func clickingAnEdgeSelectsIt() throws {
        let (c, s, _) = try make()
        click(c, 150, 25)
        #expect(s.selection == ["e"])
    }

    @Test func theFirstClickInAGroupSelectsTheGroupTheSecondTheChild() throws {
        let (c, s, _) = try make()
        click(c, 20, 220)
        #expect(s.selection == ["grp"])
        click(c, 20, 220)
        #expect(s.selection == ["kid"])
    }

    @Test func rubberBandSelectsWhatItFullyCovers() throws {
        let (c, s, _) = try make()
        drag(c, from: CGPoint(x: -20, y: -20), to: CGPoint(x: 320, y: 70))
        #expect(s.selection == ["A", "B", "e"])
        #expect(c.rubberBand == nil)
    }

    @Test func shiftRubberBandAddsToTheSelection() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        drag(c, from: CGPoint(x: 190, y: -20), to: CGPoint(x: 320, y: 70), .shift)
        #expect(s.selection == ["A", "B"])
    }

    @Test func theRubberBandIsVisibleWhileDragging() throws {
        let (c, _, _) = try make()
        drag(c, from: CGPoint(x: -20, y: -20), to: CGPoint(x: 120, y: 70), release: false)
        #expect(c.rubberBand == CGRect(x: -20, y: -20, width: 140, height: 90))
        c.mouseUp(at: CGPoint(x: 120, y: 70))
    }

    // MARK: Moving

    @Test func draggingMovesTheSelectionOnTheGridInOneUndoStep() throws {
        let (c, s, undo) = try make()
        drag(c, from: CGPoint(x: 50, y: 25), to: CGPoint(x: 83, y: 67))
        #expect(geometry(s, "A")?.x == 30 && geometry(s, "A")?.y == 40)   // 33, 42 snapped to the 10 grid
        #expect(s.selection == ["A"])
        undo.undo()
        #expect(geometry(s, "A")?.x == 0 && geometry(s, "A")?.y == 0)
        #expect(!undo.canUndo)
    }

    @Test func optionDisablesSnapping() throws {
        let (c, s, _) = try make()
        drag(c, from: CGPoint(x: 50, y: 25), to: CGPoint(x: 83, y: 67), .option)
        #expect(geometry(s, "A")?.x == 33 && geometry(s, "A")?.y == 42)
    }

    @Test func tinyMovementsAreClicksNotDrags() throws {
        let (c, s, undo) = try make()
        drag(c, from: CGPoint(x: 50, y: 25), to: CGPoint(x: 51, y: 26))
        #expect(geometry(s, "A")?.x == 0 && !undo.canUndo)
    }

    @Test func connectedEdgesFollowTheMovedShape() throws {
        let (c, s, _) = try make()
        drag(c, from: CGPoint(x: 250, y: 25), to: CGPoint(x: 250, y: 125))
        let route = try #require(c.renderer.route(of: "e"))
        #expect((route.points.last?.y ?? 0) >= 100)   // B now sits 100 lower, so the edge ends lower too
        #expect(s.currentPage.model.cells["e"]?.target == "B")
    }

    @Test func draggingAnUnselectedShapeSelectsItFirst() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        drag(c, from: CGPoint(x: 250, y: 25), to: CGPoint(x: 250, y: 75))
        #expect(s.selection == ["B"])
        #expect(geometry(s, "A")?.y == 0 && geometry(s, "B")?.y == 50)
    }

    @Test func draggingAlignsWithOtherShapesAndShowsGuidesUntilRelease() throws {
        let (c, s, _) = try make(extra: #"<mxCell id="C" vertex="1" parent="1"><mxGeometry x="400" y="123" width="100" height="50" as="geometry"/></mxCell>"#)
        c.snapsToGrid = false
        drag(c, from: CGPoint(x: 250, y: 25), to: CGPoint(x: 252, y: 146), release: false)   // B's top would be at 121: within reach of C's top (123)
        #expect(!c.guides.isEmpty)
        c.mouseUp(at: CGPoint(x: 252, y: 146))
        #expect(c.guides.isEmpty)
        #expect(geometry(s, "B")?.y == 123)
    }

    @Test func movingASelectedGroupAlsoCarriesItsChildren() throws {
        let (c, s, _) = try make()
        click(c, 20, 220)
        drag(c, from: CGPoint(x: 20, y: 220), to: CGPoint(x: 120, y: 220))   // on the child: the group moves
        #expect(s.selection == ["grp"])
        #expect(geometry(s, "grp")?.x == 100)
        #expect(geometry(s, "kid")?.x == 10)
        #expect(s.currentPage.model.absoluteBounds(of: "kid")?.minX == 110)
    }

    @Test func escapeDuringADragCancelsIt() throws {
        let (c, s, undo) = try make()
        drag(c, from: CGPoint(x: 50, y: 25), to: CGPoint(x: 150, y: 125), release: false)
        #expect(geometry(s, "A")?.x != 0)
        _ = c.keyDown(.escape, modifiers: [])
        #expect(geometry(s, "A")?.x == 0 && geometry(s, "A")?.y == 0)
        c.mouseUp(at: CGPoint(x: 150, y: 125))
        #expect(!undo.canUndo)
    }

    // MARK: Resizing and rotating

    @Test func handlesAppearOnASingleSelectedShape() throws {
        let (c, _, _) = try make()
        #expect(c.handle(at: CGPoint(x: 100, y: 50)) == nil)
        click(c, 50, 25)
        #expect(c.handle(at: CGPoint(x: 100, y: 50)) == .resize(.bottomRight))
        #expect(c.handle(at: CGPoint(x: 50, y: -20)) == .rotate)
        #expect(c.handle(at: CGPoint(x: 50, y: 25)) == nil)
    }

    @Test func draggingAHandleResizesOnTheGridInOneStep() throws {
        let (c, s, undo) = try make()
        click(c, 50, 25)
        drag(c, from: CGPoint(x: 100, y: 50), to: CGPoint(x: 147, y: 83))
        #expect(geometry(s, "A") == Geometry(x: 0, y: 0, width: 150, height: 80))
        #expect(s.selection == ["A"])
        undo.undo()
        #expect(geometry(s, "A")?.width == 100)
    }

    @Test func shiftKeepsTheAspectWhileResizing() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        drag(c, from: CGPoint(x: 100, y: 50), to: CGPoint(x: 200, y: 60), .shift)
        let g = try #require(geometry(s, "A"))
        #expect(abs(g.width / g.height - 2) < 0.0001)
    }

    @Test func draggingTheRotationHandleRotatesInFifteenDegreeStepsWithShift() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        drag(c, from: CGPoint(x: 50, y: -20), to: CGPoint(x: 150, y: 20), .shift)   // to the right of the center (50,25): 90°-ish
        let angle = Double(s.currentPage.model.cells["A"]?.style["rotation"] ?? "") ?? -1
        #expect(angle.truncatingRemainder(dividingBy: 15) == 0 && angle > 0)
    }

    // MARK: Keyboard

    @Test func arrowKeysNudgeByOnePointOrOneGridStepWithShift() throws {
        let (c, s, _) = try make()
        click(c, 50, 25)
        #expect(c.keyDown(.right, modifiers: []))
        #expect(geometry(s, "A")?.x == 1)
        #expect(c.keyDown(.down, modifiers: .shift))
        #expect(geometry(s, "A")?.y == 10)
    }

    @Test func arrowKeysDoNothingWithoutASelection() throws {
        let (c, _, _) = try make()
        #expect(!c.keyDown(.left, modifiers: []))
    }

    @Test func deleteLeavesConnectedEdgesLooseAndCommandDeleteRemovesThem() throws {
        let (c, s, undo) = try make()
        click(c, 50, 25)
        #expect(c.keyDown(.delete, modifiers: []))
        #expect(s.currentPage.model.cells["A"] == nil)
        #expect(s.currentPage.model.cells["e"]?.source == nil && s.currentPage.model.cells["e"]?.target == "B")
        #expect(s.selection.isEmpty)
        undo.undo()
        #expect(s.currentPage.model.cells["A"] != nil && s.currentPage.model.cells["e"]?.source == "A")

        click(c, 50, 25)
        #expect(c.keyDown(.delete, modifiers: .command))
        #expect(s.currentPage.model.cells["e"] == nil)
    }

    @Test func selectAllVerticesAndEdges() throws {
        let (c, s, _) = try make()
        #expect(c.keyDown(.character("a"), modifiers: .command))
        #expect(s.selection == ["A", "B", "e", "grp"])
        #expect(c.keyDown(.character("i"), modifiers: [.command, .shift]))
        #expect(s.selection == ["A", "B", "grp"])
        #expect(c.keyDown(.character("e"), modifiers: [.command, .shift]))
        #expect(s.selection == ["e"])
        _ = c.keyDown(.escape, modifiers: [])
        #expect(s.selection.isEmpty)
    }

    @Test func duplicateCopiesTheSelectionOffsetByTheGridAndSelectsTheCopy() throws {
        let (c, s, undo) = try make()
        click(c, 50, 25)
        #expect(c.duplicate())
        let copy = try #require(s.selection.first)
        #expect(copy != "A" && s.selection.count == 1)
        #expect(geometry(s, copy)?.x == 10 && geometry(s, copy)?.y == 10)
        undo.undo()
        #expect(s.currentPage.model.cells[copy] == nil)
    }

    // MARK: Labels

    @Test func doubleClickingAShapeAsksToEditItsLabel() throws {
        let (c, s, _) = try make()
        click(c, 50, 25, count: 2)
        #expect(c.editingLabel == "A" && s.selection == ["A"])
        c.finishLabelEditing(text: "Hello")
        #expect(s.currentPage.model.cells["A"]?.value == .text("Hello"))
        #expect(c.editingLabel == nil)
    }

    @Test func returnAndF2EditTheSelectedLabelAndEmptySelectionDoesNothing() throws {
        let (c, _, _) = try make()
        #expect(!c.keyDown(.return, modifiers: []))
        click(c, 250, 25)
        #expect(c.keyDown(.return, modifiers: []))
        #expect(c.editingLabel == "B")
        c.cancelLabelEditing()
        #expect(c.keyDown(.f2, modifiers: []))
        #expect(c.editingLabel == "B")
    }

    @Test func unchangedLabelsDoNotMakeAnUndoStep() throws {
        let (c, _, undo) = try make()
        click(c, 50, 25, count: 2)
        c.finishLabelEditing(text: "A")
        #expect(!undo.canUndo)
    }

    // MARK: Zoom awareness

    @Test func hitToleranceShrinksInPageUnitsWhenZoomedIn() throws {
        let (c, s, _) = try make()
        c.scale = 1
        click(c, 50, -3)   // 3 points above A
        #expect(s.selection == ["A"])
        click(c, 700, 700)
        c.scale = 4
        click(c, 50, -3)
        #expect(s.selection.isEmpty)
    }

    // MARK: Menu actions

    @Test func menuActionsSelectAndArrange() throws {
        let (c, s, undo) = try make()
        c.selectAll()
        #expect(s.selection == ["A", "B", "e", "grp"])
        c.selectVertices()
        #expect(s.selection == ["A", "B", "grp"])
        c.selectEdges()
        #expect(s.selection == ["e"])
        click(c, 50, 25)
        c.bringToFront()
        #expect(s.currentPage.model.childOrder["1"]?.last == "A")
        undo.undo()
        #expect(s.currentPage.model.childOrder["1"]?.first == "A")
        click(c, 250, 25)
        c.sendToBack()
        #expect(s.currentPage.model.childOrder["1"]?.first == "B")
    }

    @Test func copyPasteAndCutWorkThroughText() throws {
        let (c, s, undo) = try make()
        #expect(c.copyText() == nil)
        click(c, 50, 25)
        let text = try #require(c.copyText())
        #expect(c.paste(text))
        #expect(s.selection.count == 1 && s.selection != ["A"])
        let pasted = try #require(s.selection.first)
        #expect(geometry(s, pasted)?.x == 10)     // offset by one grid step
        #expect(c.paste(text))
        let second = try #require(s.selection.first)
        #expect(geometry(s, second)?.x == 20)     // and again for the next paste
        undo.undo()
        #expect(s.currentPage.model.cells[second] == nil && s.currentPage.model.cells[pasted] != nil)

        click(c, 250, 25)
        let cut = try #require(c.cutText())
        #expect(cut.contains("<mxGraphModel") && s.currentPage.model.cells["B"] == nil)
        #expect(!c.paste("not a diagram"))
    }

    @Test func pastingAPictureAddsAnImageCellAtTheGivenPoint() throws {
        let (c, s, undo) = try make()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 50, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        #expect(c.pasteImage(png, mimeType: "image/png", at: CGPoint(x: 500, y: 300)))
        let id = try #require(s.selection.first)
        let cell = try #require(s.currentPage.model.cells[id])
        #expect(cell.style["shape"] == "image" && cell.geometry?.x == 450 && cell.geometry?.y == 275)
        undo.undo()
        #expect(s.currentPage.model.cells[id] == nil)
        #expect(!c.pasteImage(Data([1, 2, 3]), mimeType: "image/png", at: .zero))
    }
}
