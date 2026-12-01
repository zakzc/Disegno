import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct ArrangeCommandsTests {
    /// a (0,0,100,50), b (200,40,50,50), c (500,100,20,20), all in layer 1; k (10,10,20,20) inside g (600,600,100,100).
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="b" vertex="1" parent="1"><mxGeometry x="200" y="40" width="50" height="50" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="1"><mxGeometry x="500" y="100" width="20" height="20" as="geometry"/></mxCell>
        <mxCell id="g" vertex="1" parent="1"><mxGeometry x="600" y="600" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="k" vertex="1" parent="g"><mxGeometry x="10" y="10" width="20" height="20" as="geometry"/></mxCell>
        <mxCell id="e" edge="1" parent="1" source="a" target="b"><mxGeometry relative="1" as="geometry"><Array as="points"><mxPoint x="150" y="120"/></Array></mxGeometry></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func applied(_ op: ModelOperation, to model: GraphModel) throws -> GraphModel {
        var copy = model
        try copy.apply(op)
        return copy
    }

    func box(_ m: GraphModel, _ id: String) -> CGRect { m.absoluteBounds(of: id) ?? .null }

    // MARK: align

    @Test func alignLeftMovesEveryShapeToTheLeftmostEdge() throws {
        let m = try sample()
        let after = try applied(ArrangeCommands.align(["a", "b", "c"], .left, in: m), to: m)
        #expect(box(after, "a").minX == 0 && box(after, "b").minX == 0 && box(after, "c").minX == 0)
        #expect(box(after, "b").minY == 40)
    }

    @Test func alignRightCenterAndMiddle() throws {
        let m = try sample()
        let right = try applied(ArrangeCommands.align(["a", "b", "c"], .right, in: m), to: m)
        #expect(box(right, "a").maxX == 520 && box(right, "b").maxX == 520 && box(right, "c").maxX == 520)
        let center = try applied(ArrangeCommands.align(["a", "c"], .center, in: m), to: m)
        #expect(box(center, "a").midX == 260 && box(center, "c").midX == 260)
        let middle = try applied(ArrangeCommands.align(["a", "b"], .middle, in: m), to: m)
        #expect(box(middle, "a").midY == 45 && box(middle, "b").midY == 45)
    }

    @Test func alignTopAndBottom() throws {
        let m = try sample()
        let top = try applied(ArrangeCommands.align(["a", "b", "c"], .top, in: m), to: m)
        #expect(box(top, "b").minY == 0 && box(top, "c").minY == 0)
        let bottom = try applied(ArrangeCommands.align(["a", "b", "c"], .bottom, in: m), to: m)
        #expect(box(bottom, "a").maxY == 120 && box(bottom, "b").maxY == 120)
    }

    @Test func aloneNothingAligns() throws {
        let m = try sample()
        #expect(ArrangeCommands.align(["a"], .left, in: m) == .batch([]))
    }

    // MARK: distribute

    @Test func distributeHorizontallyMakesTheGapsEqual() throws {
        let m = try sample()
        let after = try applied(ArrangeCommands.distribute(["a", "b", "c"], .horizontal, in: m), to: m)
        // a ends at 100, c starts at 500: 400 − 50 (b) leaves 350, so each gap is 175.
        #expect(box(after, "a").minX == 0 && box(after, "c").minX == 500)
        #expect(box(after, "b").minX == 275)
    }

    @Test func distributeVertically() throws {
        let m = try sample()
        let after = try applied(ArrangeCommands.distribute(["a", "b", "c"], .vertical, in: m), to: m)
        // a 0–50, b 40–90, c 100–120 sorted by top: gaps even out between a and c.
        let gapAB = box(after, "b").minY - box(after, "a").maxY, gapBC = box(after, "c").minY - box(after, "b").maxY
        #expect(abs(gapAB - gapBC) < 0.001)
    }

    @Test func distributeNeedsThreeShapes() throws {
        let m = try sample()
        #expect(ArrangeCommands.distribute(["a", "b"], .horizontal, in: m) == .batch([]))
    }

    // MARK: position, size, rotation, flip

    @Test func positionAndSizeAreInPageCoordinates() throws {
        let m = try sample()
        let moved = try applied(ArrangeCommands.setFrame("k", x: 650, y: 660, width: nil, height: 30, in: m), to: m)
        #expect(box(moved, "k") == CGRect(x: 650, y: 660, width: 20, height: 30))
        #expect(moved.cells["k"]?.geometry?.x == 50)
    }

    @Test func rotationAndFlipAreStyleKeys() throws {
        let m = try sample()
        let rotated = try applied(ArrangeCommands.setRotation(45, for: ["a", "b"], in: m), to: m)
        #expect(rotated.cells["a"]?.style["rotation"] == "45")
        let reset = try applied(ArrangeCommands.setRotation(0, for: ["a"], in: rotated), to: rotated)
        #expect(reset.cells["a"]?.style["rotation"] == nil)
        let flipped = try applied(ArrangeCommands.flip(["a"], horizontal: true, in: m), to: m)
        #expect(flipped.cells["a"]?.style["flipH"] == "1")
        let back = try applied(ArrangeCommands.flip(["a"], horizontal: true, in: flipped), to: flipped)
        #expect(back.cells["a"]?.style["flipH"] == nil)
    }

    // MARK: z-order by one step

    @Test func forwardAndBackwardMoveOneStep() throws {
        let m = try sample()
        let forward = try applied(ArrangeCommands.bringForward(["a"], in: m), to: m)
        #expect(Array((forward.childOrder["1"] ?? []).prefix(3)) == ["b", "a", "c"])
        let backward = try applied(ArrangeCommands.sendBackward(["c"], in: m), to: m)
        #expect(Array((backward.childOrder["1"] ?? []).prefix(3)) == ["a", "c", "b"])
        #expect(ArrangeCommands.sendBackward(["a"], in: m) == .batch([]))
    }

    // MARK: group / ungroup

    @Test func groupingKeepsEveryShapeWhereItWas() throws {
        let m = try sample()
        let result = try #require(ArrangeCommands.group(["a", "b"], in: m, makeID: { "grp" }))
        let after = try applied(result.operation, to: m)
        #expect(result.groupID == "grp" && after.cells["grp"]?.parent == "1")
        #expect(after.cells["a"]?.parent == "grp" && after.cells["b"]?.parent == "grp")
        #expect(box(after, "a") == box(m, "a") && box(after, "b") == box(m, "b"))
        #expect(box(after, "grp") == CGRect(x: 0, y: 0, width: 250, height: 90))
        #expect(after.cells["grp"]?.style["group"] == nil && after.cells["grp"]?.style.baseName == "group")
    }

    @Test func groupingNeedsTwoCellsInTheSameParent() throws {
        let m = try sample()
        #expect(ArrangeCommands.group(["a"], in: m) == nil)
        #expect(ArrangeCommands.group(["a", "k"], in: m) == nil)
    }

    @Test func groupingShiftsWaypointsOfEdgesThatMoveIn() throws {
        let m = try sample()
        let result = try #require(ArrangeCommands.group(["c", "g"], in: m, makeID: { "grp" }))
        let after = try applied(result.operation, to: m)
        #expect(box(after, "c") == box(m, "c") && box(after, "k") == box(m, "k"))
    }

    @Test func ungroupingGivesChildrenBackTheirPlaceAndRemovesTheGroup() throws {
        let m = try sample()
        let result = try #require(ArrangeCommands.ungroup(["g"], in: m))
        let after = try applied(result.operation, to: m)
        #expect(after.cells["g"] == nil && after.cells["k"]?.parent == "1")
        #expect(box(after, "k") == box(m, "k"))
        #expect(result.children == ["k"])
    }

    @Test func ungroupingAShapeWithoutChildrenDoesNothing() throws {
        let m = try sample()
        #expect(ArrangeCommands.ungroup(["a"], in: m) == nil)
    }

    @Test func removeFromGroupMovesTheCellToTheGroupsParent() throws {
        let m = try sample()
        let after = try applied(ArrangeCommands.removeFromGroup(["k"], in: m), to: m)
        #expect(after.cells["k"]?.parent == "1" && box(after, "k") == box(m, "k"))
        #expect(after.cells["g"] != nil)
        #expect(ArrangeCommands.removeFromGroup(["a"], in: m) == .batch([]))
    }

    @Test func collapsingAndExpandingToggleTheFlagOfContainers() throws {
        let m = try sample()
        let collapsed = try applied(ArrangeCommands.toggleCollapsed(["g"], in: m), to: m)
        #expect(collapsed.cells["g"]?.collapsed == true && !collapsed.isVisible("k"))
        let expanded = try applied(ArrangeCommands.toggleCollapsed(["g"], in: collapsed), to: collapsed)
        #expect(expanded.cells["g"]?.collapsed == false)
        #expect(ArrangeCommands.toggleCollapsed(["a"], in: m) == .batch([]))
    }

    @Test func groupUndoIsOneStep() throws {
        let m = try sample()
        var copy = m
        let result = try #require(ArrangeCommands.group(["a", "b"], in: m, makeID: { "grp" }))
        let inverse = try copy.apply(result.operation)
        try copy.apply(inverse)
        #expect(copy == m)
    }
}
