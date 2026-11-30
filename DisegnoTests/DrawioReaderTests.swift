import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct DrawioReaderTests {
    static let twoPages = """
    <mxfile host="app.diagrams.net" version="24.0.0" custom="keep-me">
      <diagram id="p1" name="Page-1">
        <mxGraphModel dx="1" dy="2" grid="1" gridSize="10" page="0" background="#ffffff" extra="x">
          <root>
            <mxCell id="0"/>
            <mxCell id="1" parent="0"/>
            <mxCell id="2" value="Start" style="rounded=1;fillColor=#dae8fc;" vertex="1" parent="1" myAttr="42">
              <mxGeometry x="40" y="40" width="120" height="60" as="geometry"/>
            </mxCell>
            <mxCell id="3" value="Next" style="ellipse;" vertex="1" parent="1" collapsed="1" connectable="0">
              <mxGeometry x="240.5" y="40" width="80" height="60" as="geometry">
                <mxRectangle x="1" y="2" width="30" height="40" as="alternateBounds"/>
              </mxGeometry>
            </mxCell>
            <mxCell id="4" style="edgeStyle=orthogonalEdgeStyle;" edge="1" parent="1" source="2" target="3" visible="0">
              <mxGeometry relative="1" as="geometry">
                <mxPoint x="1" y="2" as="sourcePoint"/>
                <mxPoint x="3" y="4" as="targetPoint"/>
                <Array as="points"><mxPoint x="200" y="70"/><mxPoint x="210" y="80"/></Array>
                <mxPoint x="5" y="6" as="offset"/>
              </mxGeometry>
            </mxCell>
          </root>
        </mxGraphModel>
      </diagram>
      <diagram id="p2" name="Second">
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/></root></mxGraphModel>
      </diagram>
    </mxfile>
    """

    func read(_ text: String) throws -> DrawioReadResult {
        try DrawioReader.read(Data(text.utf8))
    }

    @Test func readsPagesAndAttributes() throws {
        let file = try read(Self.twoPages).file
        #expect(file.pages.map(\.id) == ["p1", "p2"])
        #expect(file.pages.map(\.name) == ["Page-1", "Second"])
        #expect(file.attributes["host"] == "app.diagrams.net")
        #expect(file.attributes["custom"] == "keep-me")
        #expect(file.pages[0].extraAttributes["background"] == "#ffffff")
        #expect(file.pages[0].extraAttributes["extra"] == "x")
        #expect(file.pages[0].extraAttributes["gridSize"] == "10")
    }

    @Test func readsVertexFields() throws {
        let model = try read(Self.twoPages).file.pages[0].model
        let cell = try #require(model.cells["2"])
        #expect(cell.kind == .vertex)
        #expect(cell.parent == "1")
        #expect(cell.value == .text("Start"))
        #expect(cell.style["fillColor"] == "#dae8fc")
        #expect(cell.geometry == Geometry(x: 40, y: 40, width: 120, height: 60))
        #expect(cell.unknownAttributes == ["myAttr": "42"])
        #expect(cell.visible && cell.connectable && !cell.collapsed)
    }

    @Test func readsFlagsAndAlternateBounds() throws {
        let cell = try #require(read(Self.twoPages).file.pages[0].model.cells["3"])
        #expect(cell.collapsed)
        #expect(!cell.connectable)
        #expect(cell.style.baseName == "ellipse")
        #expect(cell.geometry?.x == 240.5)
        #expect(cell.geometry?.alternateBounds == CGRect(x: 1, y: 2, width: 30, height: 40))
    }

    @Test func readsEdgeTerminalsAndPoints() throws {
        let cell = try #require(read(Self.twoPages).file.pages[0].model.cells["4"])
        #expect(cell.kind == .edge)
        #expect(cell.source == "2" && cell.target == "3")
        #expect(!cell.visible)
        let geometry = try #require(cell.geometry)
        #expect(geometry.relative)
        #expect(geometry.points == [CGPoint(x: 200, y: 70), CGPoint(x: 210, y: 80)])
        #expect(geometry.sourcePoint == CGPoint(x: 1, y: 2))
        #expect(geometry.targetPoint == CGPoint(x: 3, y: 4))
        #expect(geometry.offset == CGPoint(x: 5, y: 6))
    }

    @Test func rootAndLayerKinds() throws {
        let model = try read(Self.twoPages).file.pages[0].model
        #expect(model.rootID == "0")
        #expect(model.cells["0"]?.kind == .root)
        #expect(model.cells["1"]?.kind == .layer)
        #expect(model.childOrder["0"] == ["1"])
        #expect(model.childOrder["1"] == ["2", "3", "4"])
    }

    @Test func readsBareGraphModel() throws {
        let xml = #"<mxGraphModel grid="1"><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" value="x" vertex="1" parent="1"><mxGeometry width="10" height="10" as="geometry"/></mxCell></root></mxGraphModel>"#
        let file = try read(xml).file
        #expect(file.pages.count == 1)
        #expect(file.pages[0].model.cells["a"]?.value == .text("x"))
        #expect(file.pages[0].extraAttributes["grid"] == "1")
    }

    @Test func readsCompressedPageSameAsPlain() throws {
        let packed = try DrawioCompression.compress(DrawioCompressionTests.sampleXML)
        let compressed = #"<mxfile compressed="true"><diagram id="c" name="C">\#(packed)</diagram></mxfile>"#
        let plain = #"<mxfile><diagram id="c" name="C">\#(DrawioCompressionTests.sampleXML)</diagram></mxfile>"#
        #expect(try read(compressed).file.pages == read(plain).file.pages)
        #expect(try read(compressed).file.pages[0].model.cells["2"]?.value == .text("Héllo & Wörld"))
    }

    @Test func readsObjectWrappers() throws {
        let xml = """
        <mxfile><diagram id="d" name="D"><mxGraphModel><root>
        <mxCell id="0"/><mxCell id="1" parent="0"/>
        <object label="Server" owner="ops" id="5"><mxCell style="shape=x;" vertex="1" parent="1"><mxGeometry width="10" height="10" as="geometry"/></mxCell></object>
        <UserObject label="Old" link="https://a.b" id="6"><mxCell vertex="1" parent="1"><mxGeometry as="geometry"/></mxCell></UserObject>
        </root></mxGraphModel></diagram></mxfile>
        """
        let model = try read(xml).file.pages[0].model
        let object = try #require(model.cells["5"])
        #expect(object.value == .object(tag: "object", label: "Server", attributes: ["owner": "ops"]))
        #expect(object.style["shape"] == "x")
        #expect(model.cells["6"]?.value == .object(tag: "UserObject", label: "Old", attributes: ["link": "https://a.b"]))
    }

    @Test func keepsHTMLLabelsAndNewlines() throws {
        let xml = "<mxGraphModel><root><mxCell id=\"0\"/><mxCell id=\"1\" parent=\"0\"/><mxCell id=\"2\" value=\"&lt;b&gt;a&lt;/b&gt;&amp;&#xa;b\" vertex=\"1\" parent=\"1\"/></root></mxGraphModel>"
        #expect(try read(xml).file.pages[0].model.cells["2"]?.value == .text("<b>a</b>&\nb"))
    }

    @Test func danglingTerminalIsReportedAndKept() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="e" edge="1" parent="1" source="nope"/></root></mxGraphModel>"#
        let result = try read(xml)
        #expect(result.file.pages[0].model.cells["e"]?.source == "nope")
        #expect(result.warnings.contains { $0.contains("nope") })
    }

    @Test func danglingParentIsSkippedAndReported() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" vertex="1" parent="ghost"/><mxCell id="b" vertex="1" parent="a"/></root></mxGraphModel>"#
        let result = try read(xml)
        let cells = result.file.pages[0].model.cells
        #expect(cells["a"] == nil && cells["b"] == nil)
        #expect(cells["1"] != nil)
        #expect(result.warnings.contains { $0.contains("ghost") })
    }

    @Test func missingAndDuplicateIdsAreSkippedAndReported() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell vertex="1" parent="1"/><mxCell id="a" value="first" vertex="1" parent="1"/><mxCell id="a" value="second" vertex="1" parent="1"/></root></mxGraphModel>"#
        let result = try read(xml)
        #expect(result.file.pages[0].model.cells["a"]?.value == .text("first"))
        #expect(result.file.pages[0].model.cells.count == 3)
        #expect(result.warnings.count == 2)
    }

    @Test func badNumbersBecomeZeroAndAreReported() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" vertex="1" parent="1"><mxGeometry x="abc" y="5" width="7" height="8" as="geometry"/></mxCell></root></mxGraphModel>"#
        let result = try read(xml)
        #expect(result.file.pages[0].model.cells["a"]?.geometry == Geometry(x: 0, y: 5, width: 7, height: 8))
        #expect(!result.warnings.isEmpty)
    }

    @Test func missingRootIsSynthesized() throws {
        let xml = #"<mxGraphModel><root><mxCell id="1" parent="0"/></root></mxGraphModel>"#
        let result = try read(xml)
        #expect(result.file.pages[0].model.cells["0"]?.kind == .root)
        #expect(!result.warnings.isEmpty)
    }

    @Test func rejectsNonXMLAndForeignRoots() {
        #expect(throws: DrawioError.self) { try DrawioReader.read(Data("not xml <".utf8)) }
        #expect(throws: DrawioError.self) { try DrawioReader.read(Data("<html/>".utf8)) }
        #expect(throws: DrawioError.self) { try DrawioReader.read(Data("<mxfile/>".utf8)) }
        #expect(throws: DrawioError.self) { try DrawioReader.read(Data()) }
    }

    @Test func badCompressedPageIsReportedAndOtherPagesLoad() throws {
        let xml = #"<mxfile><diagram id="bad" name="Bad">!!!</diagram><diagram id="ok" name="Ok"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/></root></mxGraphModel></diagram></mxfile>"#
        let result = try read(xml)
        #expect(result.file.pages.map(\.id) == ["ok"])
        #expect(result.warnings.contains { $0.contains("Bad") })
    }

    @Test func doesNotLoadExternalEntities() throws {
        let xml = """
        <?xml version="1.0"?><!DOCTYPE m [<!ENTITY x SYSTEM "file:///etc/hosts">]>
        <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="2" value="&x;" vertex="1" parent="1"/></root></mxGraphModel>
        """
        let value = try? read(xml).file.pages[0].model.cells["2"]?.value
        #expect(value != .text("127.0.0.1\tlocalhost"))
        if case .text(let text)? = value { #expect(!text.contains("localhost")) }
    }

    @Test func parentCyclesAreSkippedAndReported() throws {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" vertex="1" parent="b"/><mxCell id="b" vertex="1" parent="a"/><mxCell id="c" vertex="1" parent="c"/></root></mxGraphModel>"#
        let result = try read(xml)
        #expect(result.file.pages[0].model.cells.keys.sorted() == ["0", "1"])
        #expect(result.warnings.count == 3)
    }
}
