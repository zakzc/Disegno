import Foundation
import CoreGraphics
import Testing
@testable import Disegno

struct BoundsTests {
    func model(_ body: String) throws -> GraphModel {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>\#(body)</root></mxGraphModel>"#
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0].model
    }

    @Test func topLevelVertexUsesItsOwnGeometry() throws {
        let m = try model(#"<mxCell id="a" vertex="1" parent="1"><mxGeometry x="10" y="20" width="30" height="40" as="geometry"/></mxCell>"#)
        #expect(m.absoluteBounds(of: "a") == CGRect(x: 10, y: 20, width: 30, height: 40))
    }

    @Test func nestedChildrenAddTheirParentsOrigin() throws {
        let m = try model("""
        <mxCell id="g" vertex="1" parent="1"><mxGeometry x="100" y="200" width="300" height="300" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="g"><mxGeometry x="10" y="20" width="30" height="40" as="geometry"/></mxCell>
        <mxCell id="d" vertex="1" parent="c"><mxGeometry x="1" y="2" width="3" height="4" as="geometry"/></mxCell>
        """)
        #expect(m.absoluteBounds(of: "c") == CGRect(x: 110, y: 220, width: 30, height: 40))
        #expect(m.absoluteBounds(of: "d") == CGRect(x: 111, y: 222, width: 3, height: 4))
    }

    @Test func relativeVertexGeometryIsAFractionOfTheParent() throws {
        let m = try model("""
        <mxCell id="p" vertex="1" parent="1"><mxGeometry x="100" y="100" width="200" height="100" as="geometry"/></mxCell>
        <mxCell id="r" vertex="1" parent="p"><mxGeometry x="0.5" y="1" width="20" height="10" relative="1" as="geometry"><mxPoint x="5" y="-3" as="offset"/></mxGeometry></mxCell>
        """)
        #expect(m.absoluteBounds(of: "r") == CGRect(x: 205, y: 197, width: 20, height: 10))
    }

    @Test func layersAndRootHaveNoBounds() throws {
        let m = try model("")
        #expect(m.absoluteBounds(of: "0") == nil)
        #expect(m.absoluteBounds(of: "1") == nil)
        #expect(m.absoluteBounds(of: "missing") == nil)
    }

    @Test func cellsWithoutGeometryHaveNoBounds() throws {
        let m = try model(#"<mxCell id="a" vertex="1" parent="1"/>"#)
        #expect(m.absoluteBounds(of: "a") == nil)
    }

    @Test func hiddenLayersAndAncestorsHideTheirContents() throws {
        let m = try model("""
        <mxCell id="L2" parent="0" visible="0"/>
        <mxCell id="a" vertex="1" parent="L2"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        <mxCell id="h" vertex="1" parent="1" visible="0"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        <mxCell id="k" vertex="1" parent="h"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        <mxCell id="v" vertex="1" parent="1"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        """)
        #expect(!m.isVisible("a"))
        #expect(!m.isVisible("h"))
        #expect(!m.isVisible("k"))
        #expect(m.isVisible("v"))
    }

    @Test func childrenOfCollapsedCellsAreHidden() throws {
        let m = try model("""
        <mxCell id="s" vertex="1" parent="1" collapsed="1"><mxGeometry width="10" height="10" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="s"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        """)
        #expect(m.isVisible("s"))
        #expect(!m.isVisible("c"))
    }

    @Test func drawOrderFollowsLayersThenChildOrder() throws {
        let m = try model("""
        <mxCell id="b" vertex="1" parent="1"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        <mxCell id="L2" parent="0"/>
        <mxCell id="a" vertex="1" parent="L2"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        <mxCell id="c" vertex="1" parent="b"><mxGeometry width="1" height="1" as="geometry"/></mxCell>
        """)
        #expect(m.drawOrder() == ["b", "c", "a"])
    }

    @Test func veryDeepNestingDoesNotOverflowTheStack() throws {
        var body = ""
        var parent = "1"
        for index in 0..<20_000 {
            body += #"<mxCell id="c\#(index)" vertex="1" parent="\#(parent)"><mxGeometry x="1" y="1" width="10" height="10" as="geometry"/></mxCell>"#
            parent = "c\(index)"
        }
        let m = try model(body)
        #expect(m.drawOrder().count == 20_000)
        _ = m.absoluteBounds(of: "c19999")
        _ = m.isVisible("c19999")
        #expect(m.absoluteBounds(of: "c10") == CGRect(x: 11, y: 11, width: 10, height: 10))
    }
}
