import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct FormatCommandsTests {
    /// a (0,0,100,50) fill red, b (200,0,100,50) fill red + bold, c (0,100,100,50) no fill key, edge e a→b.
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" style="rounded=1;fillColor=#ff0000;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="b" style="fillColor=#ff0000;fontStyle=1;" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="1"><mxGeometry x="0" y="100" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="e" style="edgeStyle=orthogonalEdgeStyle;" edge="1" parent="1" source="a" target="b"><mxGeometry relative="1" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func applied(_ op: ModelOperation, to model: GraphModel) throws -> GraphModel {
        var copy = model
        try copy.apply(op)
        return copy
    }

    // MARK: reading values

    @Test func aValueSharedByAllIsReportedAndDifferingOnesAreMixed() throws {
        let m = try sample()
        #expect(FormatCommands.value("fillColor", of: ["a", "b"], in: m) == .value("#ff0000"))
        #expect(FormatCommands.value("fillColor", of: ["a", "c"], in: m) == .mixed)
        #expect(FormatCommands.value("fillColor", of: ["c"], in: m) == .unset)
        #expect(FormatCommands.value("rounded", of: ["a", "b"], in: m) == .mixed)
    }

    // MARK: writing values

    @Test func settingAKeyChangesEverySelectedCellAndKeepsTheRest() throws {
        let m = try sample()
        let after = try applied(FormatCommands.set("strokeColor", to: "#0000ff", for: ["a", "c"], in: m), to: m)
        #expect(after.cells["a"]?.style["strokeColor"] == "#0000ff" && after.cells["a"]?.style["rounded"] == "1")
        #expect(after.cells["c"]?.style["strokeColor"] == "#0000ff")
        #expect(after.cells["b"]?.style["strokeColor"] == nil)
    }

    @Test func nilRemovesTheKey() throws {
        let m = try sample()
        let after = try applied(FormatCommands.set("fillColor", to: nil, for: ["a", "b"], in: m), to: m)
        #expect(after.cells["a"]?.style["fillColor"] == nil && after.cells["b"]?.style["fillColor"] == nil)
        #expect(after.cells["a"]?.style["rounded"] == "1")
    }

    @Test func settingTheSameValueDoesNothing() throws {
        let m = try sample()
        #expect(FormatCommands.set("fillColor", to: "#ff0000", for: ["a", "b"], in: m) == .batch([]))
    }

    @Test func layersAndTheRootAreNeverStyled() throws {
        let m = try sample()
        #expect(FormatCommands.set("fillColor", to: "#fff", for: ["1", "0"], in: m) == .batch([]))
    }

    @Test func theUndoOfAFormatChangeRestoresTheStyle() throws {
        let m = try sample()
        var copy = m
        let inverse = try copy.apply(FormatCommands.set("fillColor", to: "#00ff00", for: ["a", "b", "c"], in: m))
        try copy.apply(inverse)
        #expect(copy == m)
    }

    // MARK: font style bits

    @Test func boldIsAFlagInFontStyleAndKeepsTheOtherBits() throws {
        var m = try sample()
        m = try applied(FormatCommands.toggleFontStyle(.italic, for: ["b"], in: m), to: m)
        #expect(m.cells["b"]?.style["fontStyle"] == "3")
        m = try applied(FormatCommands.toggleFontStyle(.bold, for: ["b"], in: m), to: m)
        #expect(m.cells["b"]?.style["fontStyle"] == "2")
    }

    @Test func togglingWithMixedStateTurnsTheFlagOnForAll() throws {
        let m = try sample()
        #expect(FormatCommands.fontStyleState(.bold, of: ["a", "b"], in: m) == nil)
        let after = try applied(FormatCommands.toggleFontStyle(.bold, for: ["a", "b"], in: m), to: m)
        #expect(after.cells["a"]?.style["fontStyle"] == "1" && after.cells["b"]?.style["fontStyle"] == "1")
        #expect(FormatCommands.fontStyleState(.bold, of: ["a", "b"], in: after) == true)
    }

    // MARK: edge routing

    @Test func routingMapsToEdgeStyleAndCurved() throws {
        let m = try sample()
        let curved = try applied(FormatCommands.setRouting(.curved, for: ["e"], in: m), to: m)
        #expect(curved.cells["e"]?.style["curved"] == "1")
        #expect(FormatCommands.routing(of: ["e"], in: curved) == .curved)
        let straight = try applied(FormatCommands.setRouting(.straight, for: ["e"], in: curved), to: curved)
        #expect(straight.cells["e"]?.style["edgeStyle"] == nil && straight.cells["e"]?.style["curved"] == nil)
        #expect(FormatCommands.routing(of: ["e"], in: straight) == .straight)
        let elbow = try applied(FormatCommands.setRouting(.elbow, for: ["e"], in: m), to: m)
        #expect(elbow.cells["e"]?.style["edgeStyle"] == "elbowEdgeStyle")
        #expect(FormatCommands.routing(of: ["e"], in: m) == .orthogonal)
    }

    // MARK: quick styles and raw style

    @Test func aQuickStyleSetsFillStrokeAndFontColors() throws {
        let m = try sample()
        let swatch = try #require(QuickStyle.all.first)
        let after = try applied(FormatCommands.apply(swatch, for: ["c"], in: m), to: m)
        #expect(after.cells["c"]?.style["fillColor"] == swatch.fill)
        #expect(after.cells["c"]?.style["strokeColor"] == swatch.stroke)
    }

    @Test func theRawStyleReplacesTheWholeStyle() throws {
        let m = try sample()
        let after = try applied(FormatCommands.setRawStyle("ellipse;fillColor=#123456;", for: "a", in: m), to: m)
        #expect(after.cells["a"]?.style.serialized() == "ellipse;fillColor=#123456;")
    }
}
