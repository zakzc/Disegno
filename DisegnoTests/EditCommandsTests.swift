import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct EditCommandsTests {
    /// Layer "1": a (0,0,10,10), g group (100,100,100,100) with c (5,5,10,10) and d (30,30,10,10),
    /// edge e a→c with a waypoint, loose edge l from (1,2) to (3,4), edge f c→d.
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" value="A" vertex="1" parent="1"><mxGeometry x="0" y="0" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="g" vertex="1" parent="1"><mxGeometry x="100" y="100" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="g"><mxGeometry x="5" y="5" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="d" vertex="1" parent="g"><mxGeometry x="30" y="30" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="e" edge="1" parent="1" source="a" target="c"><mxGeometry relative="1" as="geometry"><Array as="points"><mxPoint x="50" y="60"/></Array></mxGeometry></mxCell>
        <mxCell id="l" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="1" y="2" as="sourcePoint"/><mxPoint x="3" y="4" as="targetPoint"/></mxGeometry></mxCell>
        <mxCell id="f" edge="1" parent="g" source="c" target="d"><mxGeometry relative="1" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func applied(_ op: ModelOperation, to model: GraphModel) throws -> GraphModel {
        var copy = model
        try copy.apply(op)
        return copy
    }

    // MARK: move

    @Test func moveShiftsVertices() throws {
        let m = try sample()
        let after = try applied(EditCommands.move(["a"], by: CGSize(width: 5, height: -3), in: m), to: m)
        #expect(after.cells["a"]?.geometry?.x == 5 && after.cells["a"]?.geometry?.y == -3)
    }

    @Test func movingAGroupMovesItsChildrenOnlyOnce() throws {
        let m = try sample()
        let after = try applied(EditCommands.move(["g", "c"], by: CGSize(width: 10, height: 10), in: m), to: m)
        #expect(after.cells["g"]?.geometry?.x == 110)
        #expect(after.cells["c"]?.geometry?.x == 5)   // relative to the group, so unchanged
        #expect(after.absoluteBounds(of: "c")?.origin == CGPoint(x: 115, y: 115))
    }

    @Test func aChildMovesInItsParentsCoordinates() throws {
        let m = try sample()
        let after = try applied(EditCommands.move(["d"], by: CGSize(width: 1, height: 2), in: m), to: m)
        #expect(after.cells["d"]?.geometry?.x == 31 && after.cells["d"]?.geometry?.y == 32)
    }

    @Test func movingAnEdgeShiftsItsWaypointsAndLooseEnds() throws {
        let m = try sample()
        let after = try applied(EditCommands.move(["e", "l"], by: CGSize(width: 10, height: 20), in: m), to: m)
        #expect(after.cells["e"]?.geometry?.points == [CGPoint(x: 60, y: 80)])
        #expect(after.cells["l"]?.geometry?.sourcePoint == CGPoint(x: 11, y: 22))
        #expect(after.cells["l"]?.geometry?.targetPoint == CGPoint(x: 13, y: 24))
    }

    @Test func connectedEdgeEndsDoNotMoveWithTheEdgeAlone() throws {
        let m = try sample()
        let after = try applied(EditCommands.move(["e"], by: CGSize(width: 10, height: 10), in: m), to: m)
        #expect(after.cells["e"]?.geometry?.sourcePoint == nil && after.cells["e"]?.source == "a")
    }

    @Test func moveByNothingOrOfNothingIsEmpty() throws {
        let m = try sample()
        #expect(EditCommands.move(["a"], by: .zero, in: m) == .batch([]))
        #expect(EditCommands.move([], by: CGSize(width: 1, height: 1), in: m) == .batch([]))
        #expect(EditCommands.move(["missing"], by: CGSize(width: 1, height: 1), in: m) == .batch([]))
    }

    // MARK: resize

    @Test func resizeConvertsAbsoluteBoundsToTheParentsCoordinates() throws {
        let m = try sample()
        let after = try applied(EditCommands.resize("c", to: CGRect(x: 110, y: 120, width: 40, height: 30), in: m), to: m)
        #expect(after.cells["c"]?.geometry == Geometry(x: 10, y: 20, width: 40, height: 30))
        #expect(after.absoluteBounds(of: "c") == CGRect(x: 110, y: 120, width: 40, height: 30))
    }

    @Test func resizeNeverMakesAShapeSmallerThanOnePoint() throws {
        let m = try sample()
        let after = try applied(EditCommands.resize("a", to: CGRect(x: 0, y: 0, width: -5, height: 0), in: m), to: m)
        #expect((after.cells["a"]?.geometry?.width ?? 0) >= 1 && (after.cells["a"]?.geometry?.height ?? 0) >= 1)
    }

    // MARK: delete

    let ends: (String) -> (CGPoint, CGPoint)? = { id in
        ["e": (CGPoint(x: 10, y: 5), CGPoint(x: 105, y: 105)), "f": (CGPoint(x: 115, y: 115), CGPoint(x: 130, y: 135))][id]
    }

    @Test func deleteRemovesShapesAndTheirContents() throws {
        let m = try sample()
        let after = try applied(EditCommands.delete(["g"], withConnectedEdges: false, in: m, endpoints: ends), to: m)
        #expect(after.cells["g"] == nil && after.cells["c"] == nil && after.cells["d"] == nil)
    }

    @Test func deleteLeavesConnectedEdgesLooseWhereTheyWere() throws {
        let m = try sample()
        let after = try applied(EditCommands.delete(["a"], withConnectedEdges: false, in: m, endpoints: ends), to: m)
        let edge = try #require(after.cells["e"])
        #expect(edge.source == nil && edge.target == "c")
        #expect(edge.geometry?.sourcePoint == CGPoint(x: 10, y: 5))
    }

    @Test func deleteWithConnectionsRemovesTheEdgesToo() throws {
        let m = try sample()
        let after = try applied(EditCommands.delete(["a"], withConnectedEdges: true, in: m, endpoints: ends), to: m)
        #expect(after.cells["e"] == nil)
        #expect(after.cells["l"] != nil)
    }

    @Test func edgesInsideADeletedGroupDisappearWithIt() throws {
        let m = try sample()
        let after = try applied(EditCommands.delete(["g"], withConnectedEdges: false, in: m, endpoints: ends), to: m)
        #expect(after.cells["f"] == nil)
        #expect(after.cells["e"]?.target == nil)   // e pointed at c, which is gone
        #expect(after.cells["e"]?.geometry?.targetPoint == CGPoint(x: 105, y: 105))
    }

    @Test func selectedEdgesAreSimplyRemoved() throws {
        let m = try sample()
        let after = try applied(EditCommands.delete(["e", "l"], withConnectedEdges: false, in: m, endpoints: ends), to: m)
        #expect(after.cells["e"] == nil && after.cells["l"] == nil && after.cells["a"] != nil)
    }

    @Test func deleteSkipsTheRootAndUnknownCells() throws {
        let m = try sample()
        #expect(EditCommands.delete(["0", "missing"], withConnectedEdges: false, in: m, endpoints: ends) == .batch([]))
    }

    @Test func deleteUndoesCompletely() throws {
        let m = try sample()
        var copy = m
        let inverse = try copy.apply(EditCommands.delete(["a", "g"], withConnectedEdges: false, in: m, endpoints: ends))
        try copy.apply(inverse)
        #expect(copy == m)
    }

    // MARK: label

    @Test func setLabelKeepsObjectAttributes() throws {
        var m = try sample()
        m.cells["a"]?.value = .object(tag: "object", label: "Old", attributes: ["owner": "ops"])
        let after = try applied(EditCommands.setLabel("a", to: "New", in: m), to: m)
        #expect(after.cells["a"]?.value == .object(tag: "object", label: "New", attributes: ["owner": "ops"]))
        let plain = try applied(EditCommands.setLabel("c", to: "Hi", in: m), to: m)
        #expect(plain.cells["c"]?.value == .text("Hi"))
    }

    // MARK: z-order

    @Test func toFrontMovesCellsToTheEndKeepingTheirRelativeOrder() throws {
        let m = try sample()   // layer 1 order: a, g, e, l
        let after = try applied(EditCommands.bringToFront(["a", "g"], in: m), to: m)
        #expect(after.childOrder["1"] == ["e", "l", "a", "g"])
    }

    @Test func toBackMovesCellsToTheStart() throws {
        let m = try sample()
        let after = try applied(EditCommands.sendToBack(["e", "l"], in: m), to: m)
        #expect(after.childOrder["1"] == ["e", "l", "a", "g"])
    }

    @Test func zOrderOfCellsInDifferentParentsIsKeptPerParent() throws {
        let m = try sample()   // group g holds c, d, f
        let after = try applied(EditCommands.sendToBack(["d", "a"], in: m), to: m)
        #expect(after.childOrder["g"] == ["d", "c", "f"])
        #expect(after.childOrder["1"]?.first == "a")
    }

    @Test func zOrderOfNothingOrAlreadyInPlaceIsEmpty() throws {
        let m = try sample()
        #expect(EditCommands.bringToFront([], in: m) == .batch([]))
        #expect(EditCommands.bringToFront(["l"], in: m) == .batch([]))
        #expect(EditCommands.sendToBack(["a"], in: m) == .batch([]))
    }
}
