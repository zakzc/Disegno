import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct ConnectionTests {
    final class Counter {
        var value = 0
        func next() -> String { value += 1; return "n\(value)" }
    }

    /// a (0,0,100,50), b (200,0,100,50); group grp (0,200,100,100) holding kid (10,10,30,30) and kid2 (50,10,30,30);
    /// edge e a→b with a waypoint; edge ge inside grp kid→kid2.
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" value="A" style="fillColor=#ff0000;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="b" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="grp" vertex="1" parent="1"><mxGeometry x="0" y="200" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="kid" vertex="1" parent="grp"><mxGeometry x="10" y="10" width="30" height="30" as="geometry"/></mxCell>
        <mxCell id="kid2" vertex="1" parent="grp"><mxGeometry x="50" y="10" width="30" height="30" as="geometry"/></mxCell>
        <mxCell id="e" style="entryX=0;entryY=0.5;exitX=1;exitY=0.5;" edge="1" parent="1" source="a" target="b"><mxGeometry relative="1" as="geometry"><Array as="points"><mxPoint x="150" y="100"/></Array></mxGeometry></mxCell>
        <mxCell id="ge" edge="1" parent="grp" source="kid" target="kid2"><mxGeometry relative="1" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func applied(_ op: ModelOperation, to model: GraphModel) throws -> GraphModel {
        var copy = model
        try copy.apply(op)
        return copy
    }

    // MARK: connect

    @Test func connectCreatesAnEdgeBetweenTwoShapes() throws {
        let m = try sample()
        let result = try #require(EditCommands.connect(from: "a", to: "b", in: m, makeID: Counter().next))
        let after = try applied(result.operation, to: m)
        let edge = try #require(after.cells[result.edgeID])
        #expect(edge.kind == .edge && edge.source == "a" && edge.target == "b" && edge.parent == "1")
        #expect(edge.style["edgeStyle"] == "orthogonalEdgeStyle")
        #expect(edge.geometry?.relative == true)
        #expect(after.childOrder["1"]?.last == result.edgeID)
    }

    @Test func connectUndoesCompletely() throws {
        let m = try sample()
        let result = try #require(EditCommands.connect(from: "a", to: "b", in: m, makeID: Counter().next))
        var copy = m
        let inverse = try copy.apply(result.operation)
        try copy.apply(inverse)
        #expect(copy == m)
    }

    @Test func connectUsesAGivenStyle() throws {
        let m = try sample()
        let result = try #require(EditCommands.connect(from: "a", to: "b", style: "endArrow=none;", in: m, makeID: Counter().next))
        #expect(try applied(result.operation, to: m).cells[result.edgeID]?.style.serialized() == "endArrow=none;")
    }

    @Test func theEdgeLivesInTheLowestCommonContainer() throws {
        let m = try sample()
        let inside = try #require(EditCommands.connect(from: "kid", to: "kid2", in: m, makeID: Counter().next))
        #expect(try applied(inside.operation, to: m).cells[inside.edgeID]?.parent == "grp")
        let across = try #require(EditCommands.connect(from: "a", to: "kid", in: m, makeID: Counter().next))
        #expect(try applied(across.operation, to: m).cells[across.edgeID]?.parent == "1")
    }

    @Test func aShapeCanBeConnectedToItselfButNotToMissingCellsOrEdges() throws {
        let m = try sample()
        #expect(EditCommands.connect(from: "a", to: "a", in: m, makeID: Counter().next) != nil)
        #expect(EditCommands.connect(from: "a", to: "missing", in: m, makeID: Counter().next) == nil)
        #expect(EditCommands.connect(from: "a", to: "e", in: m, makeID: Counter().next) == nil)
        #expect(EditCommands.connect(from: "0", to: "a", in: m, makeID: Counter().next) == nil)
    }

    // MARK: clone and connect

    @Test func cloneAndConnectPlacesACopyBesideTheShapeAndJoinsThem() throws {
        let m = try sample()
        let expected: [ConnectionSide: CGPoint] = [
            .east: CGPoint(x: 160, y: 0), .south: CGPoint(x: 0, y: 110), .west: CGPoint(x: -160, y: 0), .north: CGPoint(x: 0, y: -110),
        ]
        for (side, origin) in expected {
            let result = try #require(EditCommands.cloneAndConnect("a", side: side, in: m, makeID: Counter().next))
            let after = try applied(result.operation, to: m)
            let clone = try #require(after.cells[result.cloneID])
            #expect(clone.geometry?.x == origin.x && clone.geometry?.y == origin.y, "\(side)")
            #expect(clone.geometry?.width == 100 && clone.geometry?.height == 50)
            #expect(clone.value == .text("A") && clone.style["fillColor"] == "#ff0000")
            let edge = try #require(after.cells[result.edgeID])
            #expect(edge.source == "a" && edge.target == result.cloneID)
        }
    }

    @Test func cloneAndConnectInsideAContainerUsesItsCoordinates() throws {
        let m = try sample()
        let result = try #require(EditCommands.cloneAndConnect("kid", side: .east, in: m, makeID: Counter().next))
        let after = try applied(result.operation, to: m)
        let clone = try #require(after.cells[result.cloneID])
        #expect(clone.parent == "grp" && clone.geometry?.x == 100 && clone.geometry?.y == 10)
        #expect(after.cells[result.edgeID]?.parent == "grp")
    }

    @Test func cloneAndConnectIsOneUndoStepAndUsesTheEdgeStyle() throws {
        let m = try sample()
        let result = try #require(EditCommands.cloneAndConnect("a", side: .east, edgeStyle: "endArrow=open;", in: m, makeID: Counter().next))
        var copy = m
        let inverse = try copy.apply(result.operation)
        #expect(copy.cells[result.edgeID]?.style.serialized() == "endArrow=open;")
        try copy.apply(inverse)
        #expect(copy == m)
    }

    @Test func cloneAndConnectNeedsAShape() throws {
        let m = try sample()
        #expect(EditCommands.cloneAndConnect("e", side: .east, in: m, makeID: Counter().next) == nil)
        #expect(EditCommands.cloneAndConnect("missing", side: .east, in: m, makeID: Counter().next) == nil)
    }

    @Test func connectToAPointMakesAnEdgeWithAFreeEnd() throws {
        let m = try sample()
        let result = try #require(EditCommands.connectToPoint(from: "kid", at: CGPoint(x: 150, y: 260), style: "endArrow=open;", in: m, makeID: Counter().next))
        let after = try applied(result.operation, to: m)
        let edge = try #require(after.cells[result.edgeID])
        #expect(edge.source == "kid" && edge.target == nil && edge.parent == "grp")
        #expect(edge.geometry?.targetPoint == CGPoint(x: 150, y: 60))   // relative to grp at (0,200)
        #expect(edge.style.serialized() == "endArrow=open;")
        #expect(EditCommands.connectToPoint(from: "e", at: .zero, in: m, makeID: Counter().next) == nil)
    }

    // MARK: reconnect

    @Test func reconnectingAnEndToAnotherShapeClearsItsConstraint() throws {
        let m = try sample()
        let after = try applied(EditCommands.reconnect("e", end: .target, to: .shape("kid", side: nil), in: m), to: m)
        let edge = try #require(after.cells["e"])
        #expect(edge.target == "kid" && edge.source == "a")
        #expect(edge.style["entryX"] == nil && edge.style["entryY"] == nil)
        #expect(edge.style["exitX"] == "1")   // the other end keeps its constraint
    }

    @Test func reconnectingToASideSetsTheConstraint() throws {
        let m = try sample()
        let after = try applied(EditCommands.reconnect("e", end: .target, to: .shape("kid", side: .north), in: m), to: m)
        #expect(after.cells["e"]?.style["entryX"] == "0.5" && after.cells["e"]?.style["entryY"] == "0")
    }

    @Test func releasingAnEndInEmptySpaceMakesItLoose() throws {
        let m = try sample()
        let after = try applied(EditCommands.reconnect("e", end: .source, to: .point(CGPoint(x: 40, y: 300)), in: m), to: m)
        let edge = try #require(after.cells["e"])
        #expect(edge.source == nil && edge.target == "b")
        #expect(edge.geometry?.sourcePoint == CGPoint(x: 40, y: 300))
        #expect(edge.style["exitX"] == nil)
    }

    @Test func loosePointsAreStoredRelativeToTheEdgesParent() throws {
        let m = try sample()
        let after = try applied(EditCommands.reconnect("ge", end: .target, to: .point(CGPoint(x: 150, y: 260)), in: m), to: m)
        #expect(after.cells["ge"]?.geometry?.targetPoint == CGPoint(x: 150, y: 60))   // grp is at (0,200)
    }

    @Test func reconnectingToAShapeDropsTheLoosePoint() throws {
        var m = try sample()
        m = try applied(EditCommands.reconnect("e", end: .target, to: .point(CGPoint(x: 5, y: 5)), in: m), to: m)
        let after = try applied(EditCommands.reconnect("e", end: .target, to: .shape("b", side: nil), in: m), to: m)
        #expect(after.cells["e"]?.target == "b" && after.cells["e"]?.geometry?.targetPoint == nil)
    }

    @Test func reconnectToAnUnknownShapeChangesNothing() throws {
        let m = try sample()
        #expect(EditCommands.reconnect("e", end: .target, to: .shape("missing", side: nil), in: m) == .batch([]))
        #expect(EditCommands.reconnect("a", end: .target, to: .shape("b", side: nil), in: m) == .batch([]))
    }

    // MARK: waypoints

    @Test func addingAWaypointPicksTheRightPlaceAlongTheLine() throws {
        let m = try sample()   // e has one waypoint (150,100); route: start, waypoint, end
        let route = [CGPoint(x: 100, y: 25), CGPoint(x: 150, y: 100), CGPoint(x: 200, y: 25)]
        let before = try applied(EditCommands.addWaypoint("e", at: CGPoint(x: 120, y: 60), route: route, in: m), to: m)
        #expect(before.cells["e"]?.geometry?.points == [CGPoint(x: 120, y: 60), CGPoint(x: 150, y: 100)])
        let after = try applied(EditCommands.addWaypoint("e", at: CGPoint(x: 180, y: 60), route: route, in: m), to: m)
        #expect(after.cells["e"]?.geometry?.points == [CGPoint(x: 150, y: 100), CGPoint(x: 180, y: 60)])
    }

    @Test func addingAWaypointToAStraightEdgeMakesItBend() throws {
        let m = try sample()
        let route = [CGPoint(x: 20, y: 270), CGPoint(x: 60, y: 270)]
        let after = try applied(EditCommands.addWaypoint("ge", at: CGPoint(x: 40, y: 300), route: route, in: m), to: m)
        #expect(after.cells["ge"]?.geometry?.points == [CGPoint(x: 40, y: 100)])   // relative to grp (0,200)
    }

    @Test func movingAndRemovingWaypoints() throws {
        let m = try sample()
        let moved = try applied(EditCommands.moveWaypoint("e", index: 0, to: CGPoint(x: 160, y: 110), in: m), to: m)
        #expect(moved.cells["e"]?.geometry?.points == [CGPoint(x: 160, y: 110)])
        let removed = try applied(EditCommands.removeWaypoint("e", index: 0, in: m), to: m)
        #expect(removed.cells["e"]?.geometry?.points.isEmpty == true)
        #expect(EditCommands.moveWaypoint("e", index: 5, to: .zero, in: m) == .batch([]))
        #expect(EditCommands.removeWaypoint("e", index: 5, in: m) == .batch([]))
    }

    @Test func clearingWaypointsStraightensTheEdge() throws {
        let m = try sample()
        let after = try applied(EditCommands.clearWaypoints("e", in: m), to: m)
        #expect(after.cells["e"]?.geometry?.points.isEmpty == true)
        #expect(EditCommands.clearWaypoints("ge", in: m) == .batch([]))   // nothing to clear
    }

    // MARK: edge label

    @Test func movingTheLabelStoresItsPositionAlongAndBesideTheLine() throws {
        let m = try sample()
        let route = [CGPoint(x: 0, y: 0), CGPoint(x: 200, y: 0)]
        let after = try applied(EditCommands.moveEdgeLabel("e", to: CGPoint(x: 150, y: 20), route: route, in: m), to: m)
        let geometry = try #require(after.cells["e"]?.geometry)
        #expect(abs(geometry.x - 0.5) < 0.0001 && abs(geometry.y - 20) < 0.0001 && geometry.offset == nil)
        let back = EdgePath.labelPoint(route, geometry: geometry)
        #expect(abs(back.x - 150) < 0.01 && abs(back.y - 20) < 0.01)
    }

    @Test func theStoredLabelPositionRoundTripsOnABentLine() throws {
        let m = try sample()
        let route = [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]
        for target in [CGPoint(x: 50, y: -10), CGPoint(x: 110, y: 60), CGPoint(x: 90, y: 30)] {
            let after = try applied(EditCommands.moveEdgeLabel("e", to: target, route: route, in: m), to: m)
            let back = EdgePath.labelPoint(route, geometry: try #require(after.cells["e"]?.geometry))
            #expect(abs(back.x - target.x) < 0.01 && abs(back.y - target.y) < 0.01, "\(target)")
        }
    }

    @Test func aDegenerateRouteLeavesTheLabelAlone() throws {
        let m = try sample()
        #expect(EditCommands.moveEdgeLabel("e", to: CGPoint(x: 1, y: 1), route: [CGPoint(x: 5, y: 5)], in: m) == .batch([]))
    }

    // MARK: connection points

    @Test func sideArrowsAndConnectionPointsSitOnTheMiddleOfEachSide() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 50)
        #expect(ConnectionSide.north.point(in: bounds) == CGPoint(x: 50, y: 0))
        #expect(ConnectionSide.east.point(in: bounds) == CGPoint(x: 100, y: 25))
        #expect(ConnectionSide.south.point(in: bounds) == CGPoint(x: 50, y: 50))
        #expect(ConnectionSide.west.point(in: bounds) == CGPoint(x: 0, y: 25))
        #expect(ConnectionSide.east.opposite == .west && ConnectionSide.north.opposite == .south)
        #expect(ConnectionPoints.side(near: CGPoint(x: 52, y: 2), in: bounds, tolerance: 6) == .north)
        #expect(ConnectionPoints.side(near: CGPoint(x: 103, y: 25), in: bounds, tolerance: 6) == .east)
        #expect(ConnectionPoints.side(near: CGPoint(x: 50, y: 25), in: bounds, tolerance: 6) == nil)
    }
}

struct DefaultStyleTests {
    @Test func theDefaultFillsOnlyWhatTheItemLeavesOut() {
        let merged = DefaultStyles.merged(Style("rounded=1;fillColor=#fff;"), with: "fillColor=#000;fontSize=14;strokeColor=#111;")
        #expect(merged.serialized() == "rounded=1;fillColor=#fff;fontSize=14;strokeColor=#111;")
        #expect(DefaultStyles.merged(Style("a=1;"), with: nil).serialized() == "a=1;")
        #expect(DefaultStyles.merged(Style("a=1;"), with: "").serialized() == "a=1;")
    }

    @Test func onlyTheLookIsCopiedFromASelectedShape() {
        let visual = DefaultStyles.visualStyle(from: Style("ellipse;fillColor=#fff;shape=hexagon;fontSize=14;whiteSpace=wrap;rounded=1;shadow=1;"))
        #expect(visual == "fillColor=#fff;fontSize=14;rounded=1;shadow=1;")
        #expect(DefaultStyles.visualStyle(from: Style("ellipse;")) == "")
    }

    @Test func insertionAppliesTheDefaultToSingleShapesOnly() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/></root></mxGraphModel>"#
        let model = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        let sections = ShapeCatalog.sections()
        let rectangle = try #require(sections.flatMap(\.items).first { $0.id == "g-rectangle" })
        let postit = try #require(sections.flatMap(\.items).first { $0.id == "preset-postit-yellow" })
        func style(of item: LibraryItem) throws -> Style {
            let result = try #require(Insertion.insert(item, at: .zero, into: model, parent: nil, gridSize: nil, defaultVertexStyle: "strokeColor=#123456;fontSize=20;"))
            var after = model
            try after.apply(result.operation)
            return try #require(after.cells[result.selection[0]]).style
        }
        let plain = try style(of: rectangle)
        #expect(plain["strokeColor"] == "#123456" && plain["fontSize"] == "20")
        let note = try style(of: postit)
        #expect(note["strokeColor"] == "#E6C84C" && note["fontSize"] == "16")   // presets keep their own look
    }
}
