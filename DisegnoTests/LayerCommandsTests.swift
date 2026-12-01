import Foundation
import Testing
@testable import Disegno

struct LayerCommandsTests {
    /// Layers "1" (Background, holds a and b) and "2" (Notes, holds c).
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" value="Background" parent="0"/><mxCell id="2" value="Notes" parent="0"/>
        <mxCell id="a" vertex="1" parent="1"><mxGeometry x="0" y="0" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="b" vertex="1" parent="1"><mxGeometry x="20" y="0" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="2"><mxGeometry x="40" y="0" width="10" height="10" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func applied(_ op: ModelOperation, to model: GraphModel) throws -> GraphModel {
        var copy = model
        try copy.apply(op)
        return copy
    }

    @Test func layersAreListedBackToFront() throws {
        #expect(LayerCommands.layers(in: try sample()) == ["1", "2"])
    }

    @Test func addingALayerPutsItOnTopWithAName() throws {
        let m = try sample()
        let result = LayerCommands.add(named: "Ideas", in: m, makeID: { "L3" })
        let after = try applied(result.operation, to: m)
        #expect(LayerCommands.layers(in: after) == ["1", "2", "L3"])
        #expect(LayerCommands.name(of: "L3", in: after) == "Ideas")
        #expect(after.cells["L3"]?.kind == .layer)
    }

    @Test func aLayerWithoutAValueIsCalledByNumber() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/></root></mxGraphModel>"#
        let m = try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
        #expect(LayerCommands.name(of: "1", in: m) == "Layer 1")
    }

    @Test func renamingChangesTheName() throws {
        let m = try sample()
        let after = try applied(LayerCommands.rename("2", to: "Sticky", in: m), to: m)
        #expect(LayerCommands.name(of: "2", in: after) == "Sticky")
        #expect(LayerCommands.rename("2", to: "   ", in: m) == .batch([]))
    }

    @Test func deletingRemovesTheLayerAndItsShapesButNeverTheLastLayer() throws {
        let m = try sample()
        let after = try applied(LayerCommands.delete("2", in: m), to: m)
        #expect(after.cells["2"] == nil && after.cells["c"] == nil && after.cells["a"] != nil)
        #expect(LayerCommands.delete("1", in: after) == .batch([]))
    }

    @Test func movingALayerUpAndDownChangesTheOrder() throws {
        let m = try sample()
        let down = try applied(LayerCommands.move("2", by: -1, in: m), to: m)
        #expect(LayerCommands.layers(in: down) == ["2", "1"])
        #expect(LayerCommands.move("2", by: 1, in: m) == .batch([]))
    }

    @Test func hidingAndLockingAreReversibleFlags() throws {
        let m = try sample()
        let hidden = try applied(LayerCommands.setVisible("1", false, in: m), to: m)
        #expect(!hidden.isVisible("a") && hidden.isVisible("c"))
        let locked = try applied(LayerCommands.setLocked("2", true, in: m), to: m)
        #expect(locked.isLocked("c") && !locked.isLocked("a"))
        #expect(locked.isVisible("c"))
        let unlocked = try applied(LayerCommands.setLocked("2", false, in: locked), to: locked)
        #expect(!unlocked.isLocked("c"))
        var copy = m
        let inverse = try copy.apply(LayerCommands.setVisible("1", false, in: m))
        #expect(!copy.isVisible("a"))
        try copy.apply(inverse)
        #expect(copy.isVisible("a"))
    }

    @Test func movingTheSelectionToAnotherLayerKeepsPositionsAndTopLevelOnly() throws {
        let m = try sample()
        let after = try applied(LayerCommands.moveToLayer(["a", "b"], layer: "2", in: m), to: m)
        #expect(after.cells["a"]?.parent == "2" && after.cells["b"]?.parent == "2")
        #expect(after.childOrder["2"] == ["c", "a", "b"])
        #expect(after.cells["a"]?.geometry == m.cells["a"]?.geometry)
        #expect(LayerCommands.moveToLayer(["a"], layer: "1", in: m) == .batch([]))
    }

    @Test func theLayerOfACellIsFoundByWalkingUp() throws {
        let m = try sample()
        #expect(LayerCommands.layer(of: "c", in: m) == "2")
    }
}
