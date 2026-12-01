import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct ClipboardTests {
    /// Layer "1": a (0,0,10,10); g group (100,100,100,100) with c (5,5,10,10), d (30,30,10,10);
    /// edge e a→c, edge f c→d (inside g), edge x a→d, and an unrelated vertex z.
    func sample() throws -> GraphModel {
        let xml = """
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="a" value="A" vertex="1" parent="1"><mxGeometry x="0" y="0" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="g" style="group;" vertex="1" parent="1"><mxGeometry x="100" y="100" width="100" height="100" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="g"><mxGeometry x="5" y="5" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="d" vertex="1" parent="g"><mxGeometry x="30" y="30" width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="e" edge="1" parent="1" source="a" target="c"><mxGeometry relative="1" as="geometry"><Array as="points"><mxPoint x="50" y="60"/></Array></mxGeometry></mxCell>
        <mxCell id="f" edge="1" parent="g" source="c" target="d"><mxGeometry relative="1" as="geometry"/></mxCell>
        <mxCell id="x" edge="1" parent="1" source="a" target="d"><mxGeometry relative="1" as="geometry"/></mxCell>
        <mxCell id="z" vertex="1" parent="1"><mxGeometry x="500" y="500" width="10" height="10" as="geometry"/></mxCell>
        </root></mxGraphModel>
        """
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    func copied(_ ids: Set<String>, _ model: GraphModel) throws -> GraphModel {
        let text = try #require(Clipboard.xml(for: ids, in: model))
        return try DrawioReader.read(Data(text.utf8)).file.pages[0].model
    }

    final class Counter {
        var value = 0
        func next() -> String { value += 1; return "n\(value)" }
    }

    // MARK: copy

    @Test func copyHoldsTheSelectionItsContentsAndTheEdgesBetweenThem() throws {
        let m = try copied(["a", "g"], try sample())
        #expect(Set(m.cells.keys) == ["0", "1", "a", "g", "c", "d", "e", "f", "x"])   // e, x join a with c, d; f is inside g
        #expect(m.cells["z"] == nil)
    }

    @Test func copyOfOneShapeLeavesOutEdgesToOtherShapes() throws {
        let m = try copied(["a"], try sample())
        #expect(Set(m.cells.keys) == ["0", "1", "a"])
    }

    @Test func aChildCopiedWithoutItsGroupKeepsItsPageCoordinates() throws {
        let m = try copied(["c"], try sample())
        #expect(m.cells["c"]?.parent == "1")
        #expect(m.cells["c"]?.geometry?.x == 105 && m.cells["c"]?.geometry?.y == 105)
    }

    @Test func copyIsPlainDrawioXMLThatDrawioCanPaste() throws {
        let text = try #require(Clipboard.xml(for: ["a"], in: try sample()))
        #expect(text.hasPrefix("<mxGraphModel"))
        #expect(!text.contains("<mxfile"))
    }

    @Test func copyOfNothingIsNil() throws {
        #expect(Clipboard.xml(for: [], in: try sample()) == nil)
        #expect(Clipboard.xml(for: ["0", "1", "missing"], in: try sample()) == nil)
    }

    // MARK: paste

    @Test func pasteGivesEveryCellANewIDAndKeepsTheStructure() throws {
        let m = try sample()
        let text = try #require(Clipboard.xml(for: ["a", "g"], in: m))
        let counter = Counter()
        let result = try #require(Clipboard.paste(text, into: m, parent: "1", offset: .zero, makeID: counter.next))
        var after = m
        try after.apply(result.operation)
        #expect(after.cells.count == m.cells.count + 7)         // a, g, c, d, e, f, x
        #expect(result.selection.count == 4)                    // the top level: a', g' and the edges e', x' (f' is inside g')
        for old in ["a", "g", "c", "d"] { #expect(after.cells[old] == m.cells[old]) }
    }

    @Test func pastedEdgesPointAtTheNewShapes() throws {
        let m = try sample()
        let text = try #require(Clipboard.xml(for: ["a", "g"], in: m))
        let result = try #require(Clipboard.paste(text, into: m, parent: "1", offset: .zero, makeID: Counter().next))
        var after = m
        try after.apply(result.operation)
        let newEdges = after.cells.values.filter { $0.kind == .edge && !["e", "f", "x"].contains($0.id) }
        #expect(newEdges.count == 3)
        for edge in newEdges {
            #expect(after.cells[edge.source ?? ""] != nil && after.cells[edge.target ?? ""] != nil)
            #expect(!["a", "c", "d"].contains(edge.source ?? "") && !["a", "c", "d"].contains(edge.target ?? ""))
        }
    }

    @Test func edgesToShapesThatWereNotCopiedBecomeLooseButStayWhereTheyWere() throws {
        let m = try sample()
        let text = try #require(Clipboard.xml(for: ["e"], in: m))
        let pasted = try DrawioReader.read(Data(text.utf8)).file.pages[0].model
        #expect(pasted.cells["e"] != nil)
        let result = try #require(Clipboard.paste(text, into: m, parent: "1", offset: .zero, makeID: Counter().next))
        var after = m
        try after.apply(result.operation)
        let edge = try #require(after.cells[result.selection[0]])
        #expect(edge.source == nil && edge.target == nil)
    }

    @Test func offsetMovesTopLevelCellsOnly() throws {
        let m = try sample()
        let text = try #require(Clipboard.xml(for: ["g", "e", "a"], in: m))
        let result = try #require(Clipboard.paste(text, into: m, parent: "1", offset: CGSize(width: 10, height: 20), makeID: Counter().next))
        var after = m
        try after.apply(result.operation)
        let newGroup = try #require(result.selection.compactMap { after.cells[$0] }.first { $0.style.baseName == "group" })
        #expect(newGroup.geometry?.x == 110 && newGroup.geometry?.y == 120)
        let child = try #require(after.cells.values.first { $0.parent == newGroup.id && $0.geometry?.x == 5 })
        #expect(child.geometry?.y == 5)   // relative to its group: unchanged
    }

    @Test func pasteTwiceNeverCollides() throws {
        var m = try sample()
        let text = try #require(Clipboard.xml(for: ["a"], in: m))
        for _ in 0..<3 {
            let result = try #require(Clipboard.paste(text, into: m, parent: "1", offset: .zero))
            try m.apply(result.operation)
        }
        let original = try sample()
        #expect(m.cells.count == original.cells.count + 3)
    }

    @Test func pasteIntoAContainerUsesItAsParent() throws {
        let m = try sample()
        let text = try #require(Clipboard.xml(for: ["z"], in: m))
        let result = try #require(Clipboard.paste(text, into: m, parent: "g", offset: .zero, makeID: Counter().next))
        var after = m
        try after.apply(result.operation)
        #expect(after.cells[result.selection[0]]?.parent == "g")
        #expect(after.childOrder["g"]?.last == result.selection[0])
    }

    @Test func pastingJunkOrNothingGivesNothing() throws {
        let m = try sample()
        #expect(Clipboard.paste("hello world", into: m, parent: "1", offset: .zero) == nil)
        #expect(Clipboard.paste("<html/>", into: m, parent: "1", offset: .zero) == nil)
        #expect(Clipboard.paste(#"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/></root></mxGraphModel>"#, into: m, parent: "1", offset: .zero) == nil)
        #expect(Clipboard.paste(#"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/></root></mxGraphModel>"#, into: m, parent: "nope", offset: .zero) == nil)
    }

    @Test func pasteUndoesInOneStep() throws {
        let m = try sample()
        let text = try #require(Clipboard.xml(for: ["a", "g"], in: m))
        let result = try #require(Clipboard.paste(text, into: m, parent: "1", offset: .zero))
        var after = m
        let inverse = try after.apply(result.operation)
        try after.apply(inverse)
        #expect(after == m)
    }

    // MARK: duplicate

    @Test func duplicateCopiesInPlaceWithAnOffsetIntoTheSameParent() throws {
        let m = try sample()
        let result = try #require(Clipboard.duplicate(["c"], in: m, offset: CGSize(width: 10, height: 10), makeID: Counter().next))
        var after = m
        try after.apply(result.operation)
        let copy = try #require(after.cells[result.selection[0]])
        #expect(copy.parent == "g")
        #expect(copy.geometry?.x == 15 && copy.geometry?.y == 15)   // c was at (5,5) in g
    }

    // MARK: images

    @Test func anImageBecomesAnImageCellSizedToFit() throws {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 300, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        let cell = try #require(Clipboard.imageCell(from: png, mimeType: "image/png", id: "img", parent: "1", center: CGPoint(x: 200, y: 100), maxSide: 300))
        #expect(cell.style["shape"] == "image")
        #expect(cell.style["image"]?.hasPrefix("data:image/png,") == true)
        #expect(cell.geometry?.width == 300 && cell.geometry?.height == 150)
        #expect(cell.geometry?.x == 50 && cell.geometry?.y == 25)
        #expect(Clipboard.imageCell(from: Data([1, 2, 3]), mimeType: "image/png", id: "x", parent: "1", center: .zero) == nil)
    }
}
