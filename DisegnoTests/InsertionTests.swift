import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct InsertionTests {
    final class Counter {
        var value = 0
        func next() -> String { value += 1; return "n\(value)" }
    }

    /// A layer, a swimlane "lane" (100,100,200,150) holding "inner", and a frame-like container "box" (400,0,200,200).
    func model() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="lane" style="swimlane;startSize=30;" vertex="1" parent="1"><mxGeometry x="100" y="100" width="200" height="150" as="geometry"/></mxCell>
        <mxCell id="inner" vertex="1" parent="lane"><mxGeometry x="20" y="50" width="40" height="40" as="geometry"/></mxCell>
        <mxCell id="box" style="container=1;fillColor=none;" vertex="1" parent="1"><mxGeometry x="400" y="0" width="200" height="200" as="geometry"/></mxCell>
        <mxCell id="plain" vertex="1" parent="1"><mxGeometry x="700" y="0" width="50" height="50" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func item(_ title: String) throws -> LibraryItem {
        try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.title == title })
    }

    /// Presets share titles with plain shapes (Card), so tests pick them by id.
    func preset(_ id: String) throws -> LibraryItem {
        try #require(ShapeCatalog.sections().flatMap(\.items).first { $0.id == id })
    }

    func inserted(_ title: String, at point: CGPoint, parent: String? = nil, grid: CGFloat? = 10, in model: GraphModel) throws -> (GraphModel, Insertion.Result) {
        let chosen = title.hasPrefix("preset-") ? try preset(title) : try item(title)
        let result = try #require(Insertion.insert(chosen, at: point, into: model, parent: parent, gridSize: grid, makeID: Counter().next))
        var after = model
        try after.apply(result.operation)
        return (after, result)
    }

    @Test func aShapeIsCenteredOnThePointAndSnappedToTheGrid() throws {
        let m = try model()
        let (after, result) = try inserted("Rectangle", at: CGPoint(x: 203, y: 98), in: m)
        let cell = try #require(after.cells[result.selection[0]])
        #expect(cell.geometry?.width == 120 && cell.geometry?.height == 60)
        #expect(cell.geometry?.x == 140 && cell.geometry?.y == 70)     // (203-60, 98-30) → snapped to 10
        #expect(cell.parent == "1")
        #expect(result.selection.count == 1)
    }

    @Test func withoutAGridTheShapeIsCenteredExactly() throws {
        let m = try model()
        let (after, result) = try inserted("Rectangle", at: CGPoint(x: 203, y: 98), grid: nil, in: m)
        #expect(after.cells[result.selection[0]]?.geometry?.x == 143 && after.cells[result.selection[0]]?.geometry?.y == 68)
    }

    @Test func insertingIsOneUndoStepAndLeavesNothingBehind() throws {
        let m = try model()
        let result = try #require(Insertion.insert(item("Circle"), at: CGPoint(x: 50, y: 50), into: m, parent: nil, gridSize: 10))
        var copy = m
        let inverse = try copy.apply(result.operation)
        try copy.apply(inverse)
        #expect(copy == m)
    }

    @Test func dropIntoAContainerMakesTheShapeItsChildWithRelativeCoordinates() throws {
        let m = try model()
        let (after, result) = try inserted("Rectangle", at: CGPoint(x: 200, y: 180), parent: "lane", in: m)
        let cell = try #require(after.cells[result.selection[0]])
        #expect(cell.parent == "lane")
        #expect(after.absoluteBounds(of: cell.id)?.midX == 200 && after.absoluteBounds(of: cell.id)?.midY == 180)
        #expect(after.childOrder["lane"]?.last == cell.id)
    }

    @Test func aMultiCellPresetKeepsItsStructure() throws {
        let m = try model()
        let (after, result) = try inserted("preset-card", at: CGPoint(x: 800, y: 300), in: m)
        #expect(result.selection.count == 1)
        let card = try #require(after.cells[result.selection[0]])
        let children = after.childOrder[card.id] ?? []
        #expect(children.count == 1)
        #expect(after.cells[children[0]]?.value == .text("Card body"))
        #expect(after.absoluteBounds(of: card.id)?.midX == 800)
    }

    @Test func aFrameGoesBehindEverythingElse() throws {
        let m = try model()
        let (after, result) = try inserted("Frame", at: CGPoint(x: 800, y: 300), in: m)
        #expect(after.childOrder["1"]?.first == result.selection[0])
    }

    @Test func otherShapesGoOnTop() throws {
        let m = try model()
        let (after, result) = try inserted("Post-it Yellow", at: CGPoint(x: 800, y: 300), in: m)
        #expect(after.childOrder["1"]?.last == result.selection[0])
    }

    @Test func theFirstTextIsReadyForEditing() throws {
        let m = try model()
        let (_, note) = try inserted("Post-it Yellow", at: CGPoint(x: 800, y: 300), in: m)
        #expect(note.editTarget == note.selection[0])
        let (after, card) = try inserted("preset-card", at: CGPoint(x: 800, y: 300), in: m)
        #expect(after.cells[card.editTarget ?? ""]?.value == .text("Card title"))
        let (_, plain) = try inserted("Rectangle", at: CGPoint(x: 800, y: 300), in: m)
        #expect(plain.editTarget == plain.selection[0])
    }

    @Test func edgeItemsBecomeLooseEdgesAroundThePoint() throws {
        let m = try model()
        let (after, result) = try inserted("Arrow", at: CGPoint(x: 800, y: 300), grid: nil, in: m)
        let edge = try #require(after.cells[result.selection[0]])
        #expect(edge.kind == .edge && edge.source == nil && edge.target == nil)
        let start = try #require(edge.geometry?.sourcePoint), end = try #require(edge.geometry?.targetPoint)
        #expect(abs((start.x + end.x) / 2 - 800) < 0.01 && abs((start.y + end.y) / 2 - 300) < 0.01)
        #expect(result.editTarget == nil)
    }

    @Test func repeatedInsertsNeverCollide() throws {
        var m = try model()
        for _ in 0..<5 {
            let result = try #require(Insertion.insert(item("Rectangle"), at: CGPoint(x: 10, y: 10), into: m, parent: nil, gridSize: 10))
            try m.apply(result.operation)
        }
        let original = try model()
        #expect(m.cells.count == original.cells.count + 5)
    }

    @Test func anUnknownParentInsertsNothing() throws {
        let m = try model()
        #expect(Insertion.insert(try item("Rectangle"), at: .zero, into: m, parent: "missing", gridSize: 10) == nil)
    }

    @Test func topLevelBoundsCoverShapesAndEdgePoints() throws {
        let sample = try model()
        let bounds = sample.topLevelBounds()
        #expect(bounds == CGRect(x: 100, y: 0, width: 650, height: 250))
        #expect(GraphModel(cells: [:], rootID: "0", childOrder: [:]).topLevelBounds() == nil)
    }
}

struct ContainerDropTests {
    func renderer(_ body: String) throws -> DiagramRenderer {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>\#(body)</root></mxGraphModel>"#
        return DiagramRenderer(page: try DrawioReader.read(Data(xml.utf8)).file.pages[0], palette: .light)
    }

    @Test func swimlanesFramesAndContainersAcceptDrops() throws {
        let r = try renderer("""
        <mxCell id="lane" style="swimlane;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="200" height="200" as="geometry"/></mxCell>
        <mxCell id="frame" style="container=1;fillColor=none;" vertex="1" parent="1"><mxGeometry x="300" y="0" width="200" height="200" as="geometry"/></mxCell>
        <mxCell id="plain" vertex="1" parent="1"><mxGeometry x="600" y="0" width="200" height="200" as="geometry"/></mxCell>
        """)
        #expect(r.containerAt(CGPoint(x: 100, y: 100)) == "lane")
        #expect(r.containerAt(CGPoint(x: 400, y: 100)) == "frame")
        #expect(r.containerAt(CGPoint(x: 700, y: 100)) == nil)
        #expect(r.containerAt(CGPoint(x: -50, y: 100)) == nil)
    }

    @Test func theInnermostContainerWins() throws {
        let r = try renderer("""
        <mxCell id="outer" style="container=1;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="400" height="400" as="geometry"/></mxCell>
        <mxCell id="inner" style="container=1;" vertex="1" parent="outer"><mxGeometry x="100" y="100" width="100" height="100" as="geometry"/></mxCell>
        """)
        #expect(r.containerAt(CGPoint(x: 150, y: 150)) == "inner")
        #expect(r.containerAt(CGPoint(x: 50, y: 50)) == "outer")
    }

    @Test func excludedAndHiddenContainersAreSkipped() throws {
        let r = try renderer("""
        <mxCell id="c" style="container=1;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="200" height="200" as="geometry"/></mxCell>
        <mxCell id="h" style="container=1;" vertex="1" parent="1" visible="0"><mxGeometry x="0" y="0" width="200" height="200" as="geometry"/></mxCell>
        """)
        #expect(r.containerAt(CGPoint(x: 100, y: 100)) == "c")
        #expect(r.containerAt(CGPoint(x: 100, y: 100), excluding: ["c"]) == nil)
    }
}
