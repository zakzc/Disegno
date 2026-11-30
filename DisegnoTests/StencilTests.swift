import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct StencilTests {
    static let xml = """
    <shapes name="mxgraph.test">
      <shape name="My Box" h="50" w="100" aspect="variable" strokewidth="inherit">
        <connections><constraint x="0.5" y="0" perimeter="1" name="N"/></connections>
        <background>
          <path><move x="0" y="0"/><line x="100" y="0"/><line x="100" y="50"/><close/></path>
        </background>
        <foreground>
          <fillstroke/>
          <fillcolor color="#ff0000"/>
          <strokecolor color="#00ff00"/>
          <rect x="10" y="10" w="20" h="10"/>
          <fillstroke/>
          <ellipse x="50" y="10" w="20" h="20"/>
          <stroke/>
        </foreground>
      </shape>
      <shape name="Fixed" h="10" w="20" aspect="fixed">
        <foreground><rect x="0" y="0" w="20" h="10"/><fill/></foreground>
      </shape>
      <shape name="Curvy" h="100" w="100" aspect="variable">
        <foreground>
          <path><move x="0" y="0"/><quad x1="50" y1="100" x2="100" y2="0"/><curve x1="100" y1="50" x2="50" y2="100" x3="0" y3="50"/>
          <arc rx="25" ry="25" x-axis-rotation="0" large-arc-flag="0" sweep-flag="1" x="0" y="0"/></path>
          <stroke/>
        </foreground>
      </shape>
    </shapes>
    """

    func library() throws -> StencilLibrary {
        try #require(StencilLibrary(xml: Data(Self.xml.utf8)))
    }

    @Test func parsesNamesAndDesignSize() throws {
        let lib = try library()
        let stencil = try #require(lib.stencil(named: "mxgraph.test.my_box"))
        #expect(stencil.width == 100 && stencil.height == 50)
        #expect(!stencil.isAspectFixed)
        #expect(try #require(lib.stencil(named: "mxgraph.test.fixed")).isAspectFixed)
    }

    @Test func lookupIsCaseAndSpaceInsensitive() throws {
        let lib = try library()
        #expect(lib.stencil(named: "mxgraph.test.My Box") != nil)
        #expect(lib.stencil(named: "MXGRAPH.TEST.MY_BOX") != nil)
        #expect(lib.stencil(named: "mxgraph.test.missing") == nil)
        #expect(lib.stencil(named: "ellipse") == nil)
    }

    @Test func aPaintOperationPaintsTheCurrentPath() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.my_box"))
        let items = stencil.primitives(in: CGRect(x: 0, y: 0, width: 100, height: 50))
        #expect(items.count == 3)
        // the background path is painted by the first foreground operation
        #expect(items[0].fill && items[0].stroke)
        #expect(items[0].path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 100, height: 50))
    }

    @Test func paintOperationsSetFillAndStroke() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.my_box"))
        let items = stencil.primitives(in: CGRect(x: 0, y: 0, width: 100, height: 50))
        #expect(items[1].fill && items[1].stroke)    // rect + fillstroke
        #expect(!items[2].fill && items[2].stroke)   // ellipse + stroke
    }

    @Test func colorChangesApplyToLaterPrimitives() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.my_box"))
        let items = stencil.primitives(in: CGRect(x: 0, y: 0, width: 100, height: 50))
        #expect(items[0].fillColor == nil)
        #expect(items[1].fillColor == "#ff0000" && items[1].strokeColor == "#00ff00")
    }

    @Test func geometryScalesToTheBounds() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.my_box"))
        let items = stencil.primitives(in: CGRect(x: 200, y: 100, width: 200, height: 100))
        #expect(items[1].path.boundingBoxOfPath == CGRect(x: 220, y: 120, width: 40, height: 20))
    }

    @Test func fixedAspectKeepsProportionsAndCenters() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.fixed"))
        let items = stencil.primitives(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        // 20×10 design in a 100×100 box: scale 5, so 100×50, centered vertically.
        #expect(items[0].path.boundingBoxOfPath == CGRect(x: 0, y: 25, width: 100, height: 50))
    }

    @Test func curvesAndArcsStayFiniteAndReturnToTheStart() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.curvy"))
        let items = stencil.primitives(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        let box = items[0].path.boundingBoxOfPath
        #expect(!box.isNull && box.width.isFinite && box.height.isFinite)
        #expect(box.maxX <= 130 && box.minX >= -30)
        let end = items[0].path.currentPoint
        #expect(abs(end.x) < 0.01 && abs(end.y) < 0.01)
    }

    @Test func outlineCombinesAllShapes() throws {
        let stencil = try #require(library().stencil(named: "mxgraph.test.my_box"))
        let rect = CGRect(x: 0, y: 0, width: 100, height: 50)
        #expect(stencil.outline(in: rect).boundingBoxOfPath == rect)
    }

    @Test func badXMLGivesNoLibrary() {
        #expect(StencilLibrary(xml: Data("not xml".utf8)) == nil)
        #expect(StencilLibrary(xml: Data("<other/>".utf8)) == nil)
    }

    @Test func shapeRegistryUsesAStencilWhenTheStyleNamesOne() throws {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 50)
        let result = ShapeRegistry.geometry(for: Style("shape=mxgraph.test.my_box;"), in: rect, library: try library())
        #expect(result.isKnown)
        #expect(result.stencilPrimitives?.count == 3)
        let missing = ShapeRegistry.geometry(for: Style("shape=mxgraph.test.nope;"), in: rect, library: try library())
        #expect(!missing.isKnown)
    }
}
