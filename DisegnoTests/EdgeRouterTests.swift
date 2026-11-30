import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct EdgeRouterTests {
    func route(_ model: GraphModel) throws -> RoutedEdge? {
        let cell = try #require(model.cells["e"])
        return EdgeRouter.route(cell, in: model)
    }

    func routeRequired(_ model: GraphModel) throws -> RoutedEdge {
        let edge = try route(model)
        return try #require(edge)
    }

    /// Two 100×50 boxes: `a` at (0,0) and `b` at the given origin, plus edge `e` with the given style/points.
    func routed(
        _ edgeStyle: String, bAt: CGPoint, points: String = "", extra: String = "",
        sourceStyle: String = "", targetStyle: String = ""
    ) throws -> RoutedEdge {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" style="\(sourceStyle)" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="b" style="\(targetStyle)" vertex="1" parent="1"><mxGeometry x="\(bAt.x)" y="\(bAt.y)" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="e" style="\(edgeStyle)" edge="1" parent="1" source="a" target="b"><mxGeometry relative="1" as="geometry">\(points)</mxGeometry></mxCell>
        \(extra)
        </root></mxGraphModel>
        """
        let model = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        return try routeRequired(model)
    }

    func same(_ a: [CGPoint], _ b: [CGPoint]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { abs($0.x - $1.x) < 0.01 && abs($0.y - $1.y) < 0.01 }
    }

    @Test func straightEdgeConnectsTheFacingSides() throws {
        let edge = try routed("", bAt: CGPoint(x: 200, y: 0))
        #expect(same(edge.points, [CGPoint(x: 100, y: 25), CGPoint(x: 200, y: 25)]))
        #expect(!edge.isCurved)
    }

    @Test func straightEdgeBendsThroughWaypoints() throws {
        let edge = try routed("", bAt: CGPoint(x: 200, y: 0), points: #"<Array as="points"><mxPoint x="150" y="-50"/></Array>"#)
        #expect(edge.points.count == 3)
        #expect(edge.points[1] == CGPoint(x: 150, y: -50))
        // the end points face the waypoint
        #expect(abs(edge.points[0].y) < 0.01 || abs(edge.points[0].x - 100) < 0.01)
    }

    @Test func looseEdgeUsesItsTerminalPoints() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="e" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="10" y="20" as="sourcePoint"/><mxPoint x="30" y="40" as="targetPoint"/></mxGeometry></mxCell></root></mxGraphModel>"#
        let model = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        let edge = try routeRequired(model)
        #expect(same(edge.points, [CGPoint(x: 10, y: 20), CGPoint(x: 30, y: 40)]))
    }

    @Test func edgeWithNothingToConnectHasNoRoute() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="e" edge="1" parent="1"><mxGeometry relative="1" as="geometry"/></mxCell></root></mxGraphModel>"#
        let model = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        #expect(try route(model) == nil)
    }

    @Test func connectionConstraintsPinTheEndPoints() throws {
        let edge = try routed("exitX=0.5;exitY=1;entryX=0.5;entryY=0;", bAt: CGPoint(x: 0, y: 200))
        #expect(same(edge.points, [CGPoint(x: 50, y: 50), CGPoint(x: 50, y: 200)]))
    }

    @Test func ellipsePerimeterIsUsedForShapesThatAreEllipses() throws {
        let edge = try routed("", bAt: CGPoint(x: 0, y: 200), sourceStyle: "ellipse;", targetStyle: "ellipse;")
        #expect(abs(edge.points[0].x - 50) < 0.01 && abs(edge.points[0].y - 50) < 0.01)
        #expect(abs(edge.points.last!.y - 200) < 0.01)
    }

    @Test func orthogonalEdgeSideBySideBendsTwiceInTheMiddle() throws {
        let edge = try routed("edgeStyle=orthogonalEdgeStyle;", bAt: CGPoint(x: 200, y: 100))
        #expect(same(edge.points, [
            CGPoint(x: 100, y: 25), CGPoint(x: 150, y: 25), CGPoint(x: 150, y: 125), CGPoint(x: 200, y: 125),
        ]))
    }

    @Test func orthogonalEdgeAlignedBoxesIsAStraightLine() throws {
        let edge = try routed("edgeStyle=orthogonalEdgeStyle;", bAt: CGPoint(x: 200, y: 0))
        #expect(same(edge.points, [CGPoint(x: 100, y: 25), CGPoint(x: 200, y: 25)]))
    }

    @Test func orthogonalEdgeStackedBoxesGoVertically() throws {
        let edge = try routed("edgeStyle=orthogonalEdgeStyle;", bAt: CGPoint(x: 0, y: 150))
        #expect(same(edge.points, [CGPoint(x: 50, y: 50), CGPoint(x: 50, y: 150)]))
    }

    @Test func orthogonalSegmentsAreAlwaysAxisAligned() throws {
        for target in [CGPoint(x: 200, y: 100), CGPoint(x: -200, y: 100), CGPoint(x: 30, y: 200), CGPoint(x: 80, y: -120)] {
            let points = try routed("edgeStyle=orthogonalEdgeStyle;", bAt: target).points
            for (p, q) in zip(points, points.dropFirst()) {
                #expect(abs(p.x - q.x) < 0.01 || abs(p.y - q.y) < 0.01, "\(target): \(points)")
            }
        }
    }

    @Test func orthogonalWaypointMovesTheMiddleSegment() throws {
        let edge = try routed(
            "edgeStyle=orthogonalEdgeStyle;", bAt: CGPoint(x: 200, y: 100),
            points: #"<Array as="points"><mxPoint x="120" y="60"/></Array>"#
        )
        #expect(edge.points.contains { abs($0.x - 120) < 0.01 })
    }

    @Test func elbowSideToSideUsesTheMiddleColumn() throws {
        let edge = try routed("edgeStyle=elbowEdgeStyle;elbow=horizontal;", bAt: CGPoint(x: 200, y: 100))
        #expect(same(edge.points, [
            CGPoint(x: 100, y: 25), CGPoint(x: 150, y: 25), CGPoint(x: 150, y: 125), CGPoint(x: 200, y: 125),
        ]))
    }

    @Test func elbowVerticalUsesTheMiddleRow() throws {
        let edge = try routed("edgeStyle=elbowEdgeStyle;elbow=vertical;", bAt: CGPoint(x: 200, y: 150))
        #expect(same(edge.points, [
            CGPoint(x: 50, y: 50), CGPoint(x: 50, y: 100), CGPoint(x: 250, y: 100), CGPoint(x: 250, y: 150),
        ]))
    }

    @Test func entityRelationLeavesSidewaysWithASegment() throws {
        let edge = try routed("edgeStyle=entityRelationEdgeStyle;", bAt: CGPoint(x: 300, y: 100))
        #expect(edge.points.first == CGPoint(x: 100, y: 25))
        #expect(edge.points.last == CGPoint(x: 300, y: 125))
        for (p, q) in zip(edge.points, edge.points.dropFirst()) {
            #expect(abs(p.x - q.x) < 0.01 || abs(p.y - q.y) < 0.01)
        }
    }

    @Test func selfEdgeMakesALoopOutsideTheShape() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell><mxCell id="e" edge="1" parent="1" source="a" target="a"><mxGeometry relative="1" as="geometry"/></mxCell></root></mxGraphModel>"#
        let model = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        let edge = try routeRequired(model)
        #expect(edge.points.count >= 4)
        #expect(edge.points.contains { $0.x > 100 || $0.y < 0 })
    }

    @Test func curvedFlagIsPassedThrough() throws {
        #expect(try routed("curved=1;", bAt: CGPoint(x: 200, y: 100)).isCurved)
    }

    @Test func danglingTerminalFallsBackToTheTargetPoint() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" vertex="1" parent="1"><mxGeometry width="100" height="50" as="geometry"/></mxCell><mxCell id="e" edge="1" parent="1" source="a" target="gone"><mxGeometry relative="1" as="geometry"><mxPoint x="300" y="25" as="targetPoint"/></mxGeometry></mxCell></root></mxGraphModel>"#
        let model = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        let edge = try routeRequired(model)
        #expect(same(edge.points, [CGPoint(x: 100, y: 25), CGPoint(x: 300, y: 25)]))
    }
}
