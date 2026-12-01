import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct HitTestingTests {
    func renderer(_ body: String) throws -> DiagramRenderer {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>\#(body)</root></mxGraphModel>"#
        let page = try DrawioReader.read(Data(xml.utf8)).file.pages[0]
        return DiagramRenderer(page: page, palette: .light)
    }

    func vertex(_ id: String, _ style: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, parent: String = "1") -> String {
        #"<mxCell id="\#(id)" style="\#(style)" vertex="1" parent="\#(parent)"><mxGeometry x="\#(x)" y="\#(y)" width="\#(w)" height="\#(h)" as="geometry"/></mxCell>"#
    }

    // MARK: Shapes

    @Test func aFilledShapeIsHitInsideAndNotOutside() throws {
        let r = try renderer(vertex("a", "", 0, 0, 100, 50))
        #expect(r.hitTest(CGPoint(x: 50, y: 25)) == "a")
        #expect(r.hitTest(CGPoint(x: 150, y: 25)) == nil)
        #expect(r.hitTest(CGPoint(x: 50, y: -2)) == "a")      // within tolerance of the border
        #expect(r.hitTest(CGPoint(x: 50, y: -20)) == nil)
    }

    @Test func theTopmostShapeWins() throws {
        let r = try renderer(vertex("back", "", 0, 0, 100, 100) + vertex("front", "", 50, 50, 100, 100))
        #expect(r.hitTest(CGPoint(x: 75, y: 75)) == "front")
        #expect(r.hitTest(CGPoint(x: 25, y: 25)) == "back")
    }

    @Test func shapesWithoutFillAreOnlyHitOnTheirOutline() throws {
        let r = try renderer(vertex("a", "fillColor=none;", 0, 0, 100, 100))
        #expect(r.hitTest(CGPoint(x: 50, y: 50)) == nil)
        #expect(r.hitTest(CGPoint(x: 0, y: 50)) == "a")
    }

    @Test func textShapesAreHitAnywhereInsideTheirBounds() throws {
        let r = try renderer(vertex("t", "text;", 0, 0, 100, 20))
        #expect(r.hitTest(CGPoint(x: 50, y: 10)) == "t")
    }

    @Test func ellipsesIgnoreTheCornersOfTheirBounds() throws {
        let r = try renderer(vertex("o", "ellipse;", 0, 0, 100, 100))
        #expect(r.hitTest(CGPoint(x: 50, y: 50)) == "o")
        #expect(r.hitTest(CGPoint(x: 8, y: 8)) == nil)
    }

    @Test func rotatedShapesAreHitWhereTheyAreDrawn() throws {
        let r = try renderer(vertex("bar", "rotation=90;", 0, 0, 100, 20))
        #expect(r.hitTest(CGPoint(x: 50, y: 50)) == "bar")    // now vertical through x = 50
        #expect(r.hitTest(CGPoint(x: 5, y: 10)) == nil)        // where the unrotated bar was
    }

    @Test func hiddenAndCollapsedChildrenAreNotHit() throws {
        let r = try renderer(
            vertex("h", "", 0, 0, 50, 50).replacingOccurrences(of: #"vertex="1""#, with: #"vertex="1" visible="0""#)
                + vertex("g", "", 100, 0, 50, 50).replacingOccurrences(of: #"vertex="1""#, with: #"vertex="1" collapsed="1""#)
                + vertex("k", "", 10, 10, 20, 20, parent: "g")
        )
        #expect(r.hitTest(CGPoint(x: 25, y: 25)) == nil)
        #expect(r.hitTest(CGPoint(x: 120, y: 20)) == "g")
    }

    @Test func swimlaneBodiesWithoutFillAreTransparentToClicks() throws {
        let r = try renderer(vertex("s", "swimlane;startSize=20;", 0, 0, 200, 200) + vertex("inner", "", 50, 50, 50, 50, parent: "s"))
        #expect(r.hitTest(CGPoint(x: 10, y: 10)) == "s")        // header
        #expect(r.hitTest(CGPoint(x: 150, y: 150)) == nil)      // empty body
        #expect(r.hitTest(CGPoint(x: 75, y: 75)) == "inner")
    }

    // MARK: Edges

    @Test func edgesAreHitNearTheirLine() throws {
        let r = try renderer(
            vertex("a", "", 0, 0, 40, 40) + vertex("b", "", 200, 0, 40, 40)
                + #"<mxCell id="e" edge="1" parent="1" source="a" target="b"><mxGeometry relative="1" as="geometry"/></mxCell>"#
        )
        #expect(r.hitTest(CGPoint(x: 120, y: 21)) == "e")
        #expect(r.hitTest(CGPoint(x: 120, y: 40)) == nil)
        #expect(r.hitTest(CGPoint(x: 120, y: 40), tolerance: 30) == "e")
    }

    @Test func aShapeInFrontOfAnEdgeWinsOverIt() throws {
        let r = try renderer(
            #"<mxCell id="e" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="0" y="25" as="sourcePoint"/><mxPoint x="200" y="25" as="targetPoint"/></mxGeometry></mxCell>"#
                + vertex("a", "", 80, 0, 40, 50)
        )
        #expect(r.hitTest(CGPoint(x: 100, y: 25)) == "a")
        #expect(r.hitTest(CGPoint(x: 20, y: 25)) == "e")
    }

    // MARK: Rubber band

    @Test func rubberBandSelectsOnlyCellsFullyInside() throws {
        let r = try renderer(vertex("in", "", 10, 10, 20, 20) + vertex("half", "", 90, 10, 40, 20) + vertex("out", "", 300, 300, 10, 10))
        #expect(Set(r.cells(in: CGRect(x: 0, y: 0, width: 100, height: 100))) == ["in"])
        #expect(Set(r.cells(in: CGRect(x: 0, y: 0, width: 200, height: 100))) == ["in", "half"])
    }

    @Test func rubberBandOnlyConsidersTheTopLevelAndVisibleCells() throws {
        let r = try renderer(
            vertex("g", "", 0, 0, 200, 200) + vertex("child", "", 10, 10, 20, 20, parent: "g")
                + vertex("h", "", 50, 50, 10, 10).replacingOccurrences(of: #"vertex="1""#, with: #"vertex="1" visible="0""#)
        )
        #expect(Set(r.cells(in: CGRect(x: -10, y: -10, width: 300, height: 300))) == ["g"])
    }

    @Test func rubberBandSelectsEdgesFullyInside() throws {
        let r = try renderer(#"<mxCell id="e" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="10" y="10" as="sourcePoint"/><mxPoint x="50" y="10" as="targetPoint"/></mxGeometry></mxCell>"#)
        #expect(r.cells(in: CGRect(x: 0, y: 0, width: 100, height: 100)) == ["e"])
        #expect(r.cells(in: CGRect(x: 0, y: 0, width: 30, height: 100)).isEmpty)
    }

    // MARK: Groups

    @Test func clickingInsideAGroupSelectsTheGroupFirstThenTheChild() throws {
        let r = try renderer(vertex("grp", "group;", 0, 0, 100, 100) + vertex("kid", "", 10, 10, 30, 30, parent: "grp"))
        #expect(r.hitTest(CGPoint(x: 20, y: 20)) == "kid")
        #expect(r.selectionTarget(for: "kid", selection: []) == "grp")
        #expect(r.selectionTarget(for: "kid", selection: ["grp"]) == "kid")
        #expect(r.selectionTarget(for: "kid", selection: ["kid"]) == "kid")
    }

    @Test func containersLetYouSelectTheirChildrenDirectly() throws {
        let r = try renderer(vertex("s", "swimlane;", 0, 0, 100, 100) + vertex("kid", "", 10, 30, 30, 30, parent: "s"))
        #expect(r.selectionTarget(for: "kid", selection: []) == "kid")
    }

    @Test func nestedGroupsResolveToTheOutermostUnselectedGroup() throws {
        let r = try renderer(
            vertex("outer", "group;", 0, 0, 200, 200) + vertex("inner", "group;", 10, 10, 100, 100, parent: "outer")
                + vertex("kid", "", 5, 5, 20, 20, parent: "inner")
        )
        #expect(r.selectionTarget(for: "kid", selection: []) == "outer")
        #expect(r.selectionTarget(for: "kid", selection: ["outer"]) == "inner")
        #expect(r.selectionTarget(for: "kid", selection: ["inner"]) == "kid")
    }
}
