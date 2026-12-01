import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct ModelOperationTests {
    /// Layer "1" holds "a" and "g" (a group); "g" holds "c" and "d"; edge "e" joins "a" and "c".
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" value="A" vertex="1" parent="1"><mxGeometry x="0" y="0" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="g" vertex="1" parent="1"><mxGeometry x="100" y="100" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="g"><mxGeometry x="5" y="5" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="d" vertex="1" parent="g"><mxGeometry x="30" y="30" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="e" edge="1" parent="1" source="a" target="c"><mxGeometry relative="1" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func newCell(_ id: String, parent: String = "1") -> Cell {
        Cell(id: id, parent: parent, value: .text(id), kind: .vertex, geometry: Geometry(x: 1, y: 2, width: 3, height: 4))
    }

    /// Applies `op`, checks the inverse restores the model exactly, and returns the changed model.
    @discardableResult
    func roundTrip(_ op: ModelOperation, _ model: GraphModel) throws -> GraphModel {
        var changed = model
        let inverse = try changed.apply(op)
        #expect(changed != model, "the operation changed nothing")
        var restored = changed
        try restored.apply(inverse)
        #expect(restored == model)
        return changed
    }

    // MARK: add

    @Test func addAppendsOnTopOfItsParent() throws {
        let m = try roundTrip(.add(newCell("n")), try sample())
        #expect(m.cells["n"]?.value == .text("n"))
        #expect(m.childOrder["1"] == ["a", "g", "e", "n"])
    }

    @Test func addAtAnIndexInsertsThere() throws {
        let m = try roundTrip(.add(newCell("n"), at: 0), try sample())
        #expect(m.childOrder["1"]?.first == "n")
    }

    @Test func addRejectsDuplicateIDsAndUnknownParents() throws {
        var m = try sample()
        #expect(throws: ModelError.duplicateID("a")) { try m.apply(.add(newCell("a"))) }
        #expect(throws: ModelError.unknownCell("nope")) { try m.apply(.add(newCell("n", parent: "nope"))) }
        #expect(m == (try sample()))
    }

    // MARK: remove

    @Test func removeTakesTheCellOutOfItsParent() throws {
        let m = try roundTrip(.remove("a"), try sample())
        #expect(m.cells["a"] == nil)
        #expect(m.childOrder["1"] == ["g", "e"])
    }

    @Test func removeTakesTheWholeSubtreeAndUndoRestoresIt() throws {
        let m = try roundTrip(.remove("g"), try sample())
        #expect(m.cells["g"] == nil && m.cells["c"] == nil && m.cells["d"] == nil)
        #expect(m.childOrder["g"] == nil)
        #expect(m.cells["e"] != nil)   // edges are not removed by this operation
    }

    @Test func theRootAndUnknownCellsCannotBeRemoved() throws {
        var m = try sample()
        #expect(throws: ModelError.cannotRemoveRoot) { try m.apply(.remove("0")) }
        #expect(throws: ModelError.unknownCell("zzz")) { try m.apply(.remove("zzz")) }
    }

    // MARK: property changes

    @Test func setGeometryKeepsTheOldOneInTheInverse() throws {
        let m = try roundTrip(.setGeometry("a", Geometry(x: 50, y: 60, width: 10, height: 10)), try sample())
        #expect(m.cells["a"]?.geometry?.x == 50)
        try roundTrip(.setGeometry("a", nil), try sample())
    }

    @Test func setStyleAndValue() throws {
        let s = try roundTrip(.setStyle("a", Style("rounded=1;")), try sample())
        #expect(s.cells["a"]?.style["rounded"] == "1")
        let v = try roundTrip(.setValue("a", .text("New")), try sample())
        #expect(v.cells["a"]?.value == .text("New"))
    }

    @Test func setTerminalsChangesSourceAndTarget() throws {
        let m = try roundTrip(.setTerminals("e", source: "d", target: nil), try sample())
        #expect(m.cells["e"]?.source == "d" && m.cells["e"]?.target == nil)
        var bad = try sample()
        #expect(throws: ModelError.unknownCell("zzz")) { try bad.apply(.setTerminals("e", source: "zzz", target: nil)) }
    }

    // MARK: structure

    @Test func setParentMovesACellAndKeepsItsPlaceInTheNewParent() throws {
        let m = try roundTrip(.setParent("a", to: "g", at: 1), try sample())
        #expect(m.cells["a"]?.parent == "g")
        #expect(m.childOrder["g"] == ["c", "a", "d"])
        #expect(m.childOrder["1"] == ["g", "e"])
    }

    @Test func aCellCannotBecomeItsOwnDescendant() throws {
        var m = try sample()
        #expect(throws: ModelError.cycle) { try m.apply(.setParent("g", to: "c", at: nil)) }
        #expect(throws: ModelError.cycle) { try m.apply(.setParent("g", to: "g", at: nil)) }
        #expect(m == (try sample()))
    }

    @Test func reorderChangesTheZOrder() throws {
        let m = try roundTrip(.reorder("a", to: 2), try sample())
        #expect(m.childOrder["1"] == ["g", "e", "a"])
        var bad = try sample()
        #expect(throws: ModelError.invalidIndex(9)) { try bad.apply(.reorder("a", to: 9)) }
    }

    // MARK: batch

    @Test func batchAppliesInOrderAndItsInverseUndoesAllOfIt() throws {
        let op = ModelOperation.batch([
            .add(newCell("n")), .setGeometry("n", Geometry(x: 9, y: 9, width: 1, height: 1)), .remove("a"),
        ])
        let m = try roundTrip(op, try sample())
        #expect(m.cells["n"]?.geometry?.x == 9 && m.cells["a"] == nil)
    }

    @Test func aFailingBatchChangesNothing() throws {
        var m = try sample()
        let op = ModelOperation.batch([.setStyle("a", Style("x=1;")), .remove("missing")])
        #expect(throws: ModelError.self) { try m.apply(op) }
        #expect(m == (try sample()))
    }

    @Test func emptyBatchDoesNothing() throws {
        var m = try sample()
        let inverse = try m.apply(.batch([]))
        #expect(m == (try sample()) && inverse == .batch([]))
    }
}
