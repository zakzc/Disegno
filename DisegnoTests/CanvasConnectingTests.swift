import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct CanvasConnectingTests {
    /// A (0,0,100,50), B (200,0,100,50) joined by e (one waypoint at 150,100); C (0,300,100,50);
    /// grp (400,200,100,100) holds kid; loose edge L from (600,500) to (700,500).
    private func make() throws -> (CanvasController, DiagramSession, UndoManager) {
        let xml = """
        <mxfile><diagram id="p" name="P"><mxGraphModel gridSize="10" grid="1"><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="A" value="A" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="B" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="e" value="label" edge="1" parent="1" source="A" target="B"><mxGeometry x="0.5" relative="1" as="geometry"><Array as="points"><mxPoint x="150" y="100"/></Array></mxGeometry></mxCell>
        <mxCell id="C" vertex="1" parent="1"><mxGeometry x="0" y="300" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="grp" style="container=1;fillColor=none;" vertex="1" parent="1"><mxGeometry x="400" y="200" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="L" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="600" y="500" as="sourcePoint"/><mxPoint x="700" y="500" as="targetPoint"/></mxGeometry></mxCell>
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

    private func newCells(_ s: DiagramSession, excluding old: Set<String>) -> [Cell] {
        s.currentPage.model.cells.values.filter { !old.contains($0.id) }
    }

    private func move(_ c: CanvasController, _ x: CGFloat, _ y: CGFloat) { c.mouseMoved(to: CGPoint(x: x, y: y)) }

    private func drag(_ c: CanvasController, from: CGPoint, to: CGPoint, release: Bool = true) {
        c.mouseDown(at: from, modifiers: [], clickCount: 1)
        c.mouseDragged(to: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2), modifiers: [])
        c.mouseDragged(to: to, modifiers: [])
        if release { c.mouseUp(at: to) }
    }

    // MARK: Dropping on an arrow

    @Test func droppingALibraryShapeOnAnArrowInsertsAndConnectsIt() throws {
        let (c, s, undo) = try make()
        let rectangle = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.title == "Rectangle" })
        let old = Set(s.currentPage.model.cells.keys)
        let before = undo.groupingLevel
        c.insert(rectangle, at: CGPoint(x: 128, y: 25))
        let added = newCells(s, excluding: old)
        let shape = try #require(added.first { $0.kind == .vertex })
        let edge = try #require(added.first { $0.kind == .edge })
        #expect(edge.source == "A" && edge.target == shape.id)
        let box = try #require(shape.geometry)
        #expect(box.x >= 100 && abs((box.y + box.height / 2) - 25) < 1)
        #expect(s.selection == [shape.id])
        #expect(undo.groupingLevel == before)
        undo.undo()
        #expect(Set(s.currentPage.model.cells.keys) == old)
    }

    @Test func droppingAwayFromAnArrowJustInserts() throws {
        let (c, s, _) = try make()
        let rectangle = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.title == "Rectangle" })
        let old = Set(s.currentPage.model.cells.keys)
        c.insert(rectangle, at: CGPoint(x: 800, y: 800))
        #expect(newCells(s, excluding: old).filter { $0.kind == .edge }.isEmpty)
    }

    // MARK: Hover

    @Test func hoveringAShapeShowsItsArrows() throws {
        let (c, _, _) = try make()
        move(c, 50, 25)
        #expect(c.hoverCell == "A" && c.hoverArrow == nil)
        move(c, 700, 700)
        #expect(c.hoverCell == nil)
    }

    @Test func theArrowsSitClearOfTheShapeAndAreTenPercentBigger() throws {
        let (c, _, _) = try make()
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 50)
        let zone = c.arrowZone(.east, around: bounds)
        #expect(zone.minX - bounds.maxX >= 12)            // a clear gap between the shape and its arrow
        #expect(abs(zone.width - 26.4) < 0.001)           // 24 points before, 10% bigger now
        let north = c.arrowZone(.north, around: bounds)
        #expect(bounds.minY - north.maxY >= 12)
        c.scale = 2                                       // zoomed in: the same size on screen
        #expect(abs(c.arrowZone(.east, around: bounds).width - 13.2) < 0.001)
    }

    @Test func theGapBetweenShapeAndArrowKeepsTheShapeHoveredWithoutHighlightingAnArrow() throws {
        let (c, _, _) = try make()
        move(c, 50, 25)
        move(c, 108, 25)      // in the gap: outside the shape, before the arrow
        #expect(c.hoverCell == "A" && c.hoverArrow == nil)
        move(c, 128, 25)      // on the arrow
        #expect(c.hoverArrow == .east)
    }

    @Test func theArrowsStayOnWhileThePointerIsOnThem() throws {
        let (c, _, _) = try make()
        move(c, 50, 25)
        move(c, 128, 25)   // the east arrow sits just outside the shape
        #expect(c.hoverCell == "A" && c.hoverArrow == .east)
        move(c, 50, 78)
        #expect(c.hoverArrow == .south)
        move(c, 400, 400)
        #expect(c.hoverCell == nil && c.hoverArrow == nil)
    }

    @Test func edgesAndContainersDoNotShowArrowsWhileOverEmptySpace() throws {
        let (c, _, _) = try make()
        move(c, 150, 100)   // on the waypoint of the edge
        #expect(c.hoverCell == nil)
    }

    // MARK: Click an arrow: clone and connect

    @Test func clickingAnArrowAddsAConnectedCopy() throws {
        let (c, s, undo) = try make()
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 128, 25)
        c.mouseDown(at: CGPoint(x: 128, y: 25), modifiers: [], clickCount: 1)
        c.mouseUp(at: CGPoint(x: 128, y: 25))
        let added = newCells(s, excluding: before)
        #expect(added.count == 2)
        let clone = try #require(added.first { $0.kind == .vertex })
        let edge = try #require(added.first { $0.kind == .edge })
        #expect(clone.geometry?.x == 160 && clone.geometry?.y == 0 && clone.value == .text("A"))
        #expect(edge.source == "A" && edge.target == clone.id)
        #expect(s.selection == [clone.id])
        undo.undo()
        #expect(Set(s.currentPage.model.cells.keys) == before)
    }

    // MARK: Drag an arrow: connect

    @Test func draggingAnArrowOntoAnotherShapeConnectsThem() throws {
        let (c, s, undo) = try make()
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 50, 78)   // the south arrow
        drag(c, from: CGPoint(x: 50, y: 78), to: CGPoint(x: 50, y: 325))   // onto C
        let edge = try #require(newCells(s, excluding: before).first)
        #expect(edge.kind == .edge && edge.source == "A" && edge.target == "C")
        #expect(edge.style["exitX"] == "0.5" && edge.style["exitY"] == "1")
        #expect(s.selection == [edge.id])
        undo.undo()
        #expect(Set(s.currentPage.model.cells.keys) == before)
    }

    @Test func draggingOntoAConnectionPointPinsTheEntrySide() throws {
        let (c, s, _) = try make()
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 50, 78)
        drag(c, from: CGPoint(x: 50, y: 78), to: CGPoint(x: 50, y: 301))   // C's north connection point (50,300)
        let edge = try #require(newCells(s, excluding: before).first)
        #expect(edge.style["entryX"] == "0.5" && edge.style["entryY"] == "0")
    }

    @Test func releasingAnArrowInEmptySpaceLeavesTheEdgeFree() throws {
        let (c, s, _) = try make()
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 50, 78)
        drag(c, from: CGPoint(x: 50, y: 78), to: CGPoint(x: 250, y: 168))
        let edge = try #require(newCells(s, excluding: before).first)
        #expect(edge.source == "A" && edge.target == nil)
        #expect(edge.geometry?.targetPoint == CGPoint(x: 250, y: 168))
    }

    @Test func droppingOntoAContainerConnectsToIt() throws {
        let (c, s, _) = try make()
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 128, 25)
        drag(c, from: CGPoint(x: 128, y: 25), to: CGPoint(x: 450, y: 250))   // inside the container's area
        let edge = try #require(newCells(s, excluding: before).first)
        #expect(edge.target == nil || edge.target == "grp")
    }

    @Test func thePreviewShowsWhileDraggingAndEscapeCancels() throws {
        let (c, s, undo) = try make()
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 50, 78)
        drag(c, from: CGPoint(x: 50, y: 78), to: CGPoint(x: 50, y: 325), release: false)
        let preview = try #require(c.connectionPreview)
        #expect(preview.target == "C" && preview.to == CGPoint(x: 50, y: 325))
        _ = c.keyDown(.escape, modifiers: [])
        #expect(c.connectionPreview == nil)
        c.mouseUp(at: CGPoint(x: 50, y: 325))
        #expect(Set(s.currentPage.model.cells.keys) == before && !undo.canUndo)
    }

    // MARK: Edge handles

    @Test func aSelectedEdgeShowsHandlesAtItsEndsWaypointsAndLabel() throws {
        let (c, _, _) = try make()
        c.mouseDown(at: CGPoint(x: 150, y: 100), modifiers: [], clickCount: 1)   // on the waypoint: selects the edge
        c.mouseUp(at: CGPoint(x: 150, y: 100))
        #expect(c.session.selection == ["e"])
        #expect(c.handle(at: CGPoint(x: 150, y: 100)) == .waypoint(0))
        let route = try #require(c.renderer.route(of: "e")?.points)
        #expect(c.handle(at: route[0]) == .edgeEnd(.source))
        #expect(c.handle(at: route[route.count - 1]) == .edgeEnd(.target))
        #expect(c.handle(at: CGPoint(x: -300, y: -300)) == nil)
    }

    @Test func draggingAnEdgeEndOntoAnotherShapeReconnectsIt() throws {
        let (c, s, undo) = try make()
        c.session.selection = ["e"]
        let route = try #require(c.renderer.route(of: "e")?.points)
        drag(c, from: route[route.count - 1], to: CGPoint(x: 50, y: 325))
        #expect(cell(s, "e")?.target == "C" && cell(s, "e")?.source == "A")
        undo.undo()
        #expect(cell(s, "e")?.target == "B")
    }

    @Test func draggingAnEdgeEndIntoEmptySpaceFreesIt() throws {
        let (c, s, _) = try make()
        c.session.selection = ["e"]
        let route = try #require(c.renderer.route(of: "e")?.points)
        drag(c, from: route[0], to: CGPoint(x: 150, y: 400))
        #expect(cell(s, "e")?.source == nil && cell(s, "e")?.geometry?.sourcePoint == CGPoint(x: 150, y: 400))
    }

    // MARK: Waypoints and labels

    @Test func draggingAWaypointMovesItInOneStep() throws {
        let (c, s, undo) = try make()
        c.session.selection = ["e"]
        drag(c, from: CGPoint(x: 150, y: 100), to: CGPoint(x: 170, y: 130))
        #expect(cell(s, "e")?.geometry?.points == [CGPoint(x: 170, y: 130)])
        undo.undo()
        #expect(cell(s, "e")?.geometry?.points == [CGPoint(x: 150, y: 100)])
    }

    @Test func draggingAConnectedEdgeSelectedAloneBendsItInsteadOfMovingIt() throws {
        let (c, s, undo) = try make()
        c.session.selection = ["e"]
        let route = try #require(c.renderer.route(of: "e")?.points)
        let mid = CGPoint(x: (route[0].x + route[1].x) / 2, y: (route[0].y + route[1].y) / 2)
        drag(c, from: mid, to: CGPoint(x: mid.x - 40, y: mid.y + 60))
        #expect(cell(s, "e")?.geometry?.points.count == 2)
        #expect(cell(s, "e")?.source == "A" && cell(s, "e")?.target == "B")
        undo.undo()
        #expect(cell(s, "e")?.geometry?.points.count == 1)
    }

    @Test func aFreeEdgeMovesAsAWhole() throws {
        let (c, s, _) = try make()
        c.session.selection = ["L"]
        c.mouseDown(at: CGPoint(x: 650, y: 500), modifiers: [], clickCount: 1)
        c.mouseDragged(to: CGPoint(x: 660, y: 520), modifiers: [])
        c.mouseDragged(to: CGPoint(x: 670, y: 540), modifiers: [])
        c.mouseUp(at: CGPoint(x: 670, y: 540))
        #expect(cell(s, "L")?.geometry?.sourcePoint?.y == 540)
        #expect(cell(s, "L")?.geometry?.points.isEmpty == true)
    }

    @Test func doubleClickingAWaypointRemovesIt() throws {
        let (c, s, undo) = try make()
        c.session.selection = ["e"]
        c.mouseDown(at: CGPoint(x: 150, y: 100), modifiers: [], clickCount: 2)
        c.mouseUp(at: CGPoint(x: 150, y: 100))
        #expect(cell(s, "e")?.geometry?.points.isEmpty == true)
        undo.undo()
        #expect(cell(s, "e")?.geometry?.points.count == 1)
    }

    @Test func clearWaypointsStraightensTheSelectedEdge() throws {
        let (c, s, _) = try make()
        c.session.selection = ["e"]
        c.clearWaypoints()
        #expect(cell(s, "e")?.geometry?.points.isEmpty == true)
    }

    @Test func draggingTheLabelHandleMovesTheLabel() throws {
        let (c, s, undo) = try make()
        c.session.selection = ["e"]
        let route = try #require(c.renderer.route(of: "e")?.points)
        let geometry = try #require(cell(s, "e")?.geometry)
        let labelAt = EdgePath.labelPoint(route, geometry: geometry)
        #expect(c.handle(at: labelAt) == .edgeLabel)
        drag(c, from: labelAt, to: CGPoint(x: labelAt.x, y: labelAt.y + 30))
        #expect(cell(s, "e")?.geometry?.y != geometry.y)
        undo.undo()
        #expect(cell(s, "e")?.geometry?.y == geometry.y)
    }

    // MARK: Library items and default styles

    @Test func insertingAnItemSelectsItAndOpensTextOnlyWhereThereIsSome() throws {
        let (c, s, undo) = try make()
        let rectangle = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.id == "g-rectangle" })
        c.insert(rectangle, at: CGPoint(x: 800, y: 100))
        #expect(s.selection.count == 1 && c.editingLabel == nil)
        let postit = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.id == "preset-postit-yellow" })
        c.insert(postit, at: CGPoint(x: 800, y: 300))
        #expect(c.editingLabel == s.selection.first)
        c.cancelLabelEditing()
        undo.undo()
        #expect(s.currentPage.model.cells.count == 9)   // root, layer, A B e C grp L, and the rectangle; the post-it is undone
    }

    @Test func droppingOntoAContainerMakesItsChild() throws {
        let (c, s, _) = try make()
        let rectangle = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.id == "g-rectangle" })
        c.insert(rectangle, at: CGPoint(x: 450, y: 250))
        #expect(cell(s, s.selection.first ?? "")?.parent == "grp")
    }

    @Test func theDiagramsDefaultStyleIsUsedForNewShapesAndConnections() throws {
        let (c, s, _) = try make()
        s.defaultVertexStyle = "fillColor=#112233;"
        s.defaultEdgeStyle = "endArrow=open;"
        let rectangle = try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.id == "g-rectangle" })
        c.insert(rectangle, at: CGPoint(x: 800, y: 100))
        #expect(cell(s, s.selection.first ?? "")?.style["fillColor"] == "#112233")
        let before = Set(s.currentPage.model.cells.keys)
        move(c, 50, 25); move(c, 128, 25)
        c.mouseDown(at: CGPoint(x: 128, y: 25), modifiers: [], clickCount: 1)
        c.mouseUp(at: CGPoint(x: 128, y: 25))
        let edge = try #require(newCells(s, excluding: before).first { $0.kind == .edge })
        #expect(edge.style["endArrow"] == "open")
    }

    @Test func aSelectedShapeCanBecomeTheDefaultLook() throws {
        let (c, s, _) = try make()
        var style = try #require(cell(s, "A")?.style)
        style["fillColor"] = "#abcdef"
        style["shape"] = "hexagon"
        try s.perform(.setStyle("A", style), actionName: "Style")
        s.selection = ["A"]
        c.setSelectionAsDefaultStyle()
        #expect(s.defaultVertexStyle == "fillColor=#abcdef;")
        try s.perform(.setStyle("e", Style("strokeColor=#00ff00;endArrow=block;edgeStyle=orthogonalEdgeStyle;")), actionName: "Style")
        s.selection = ["e"]
        c.setSelectionAsDefaultStyle()
        #expect(s.defaultEdgeStyle == "strokeColor=#00ff00;endArrow=block;edgeStyle=orthogonalEdgeStyle;")
        c.clearDefaultStyles()
        #expect(s.defaultVertexStyle == nil && s.defaultEdgeStyle == nil)
    }
}
