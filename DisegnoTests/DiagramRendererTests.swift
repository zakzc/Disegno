import AppKit
import Foundation
import Testing
@testable import Disegno

struct DiagramRendererTests {
    func page(_ body: String, attributes: String = "") throws -> DiagramPage {
        let xml = #"<mxGraphModel \#(attributes)><root><mxCell id="0"/><mxCell id="1" parent="0"/>\#(body)</root></mxGraphModel>"#
        return try DrawioReader.read(Data(xml.utf8)).file.pages[0]
    }

    /// Renders at 1× with no padding and returns the RGB bytes of one page point (no color management).
    func pixel(_ page: DiagramPage, at point: CGPoint, palette: CanvasBackground = .light) throws -> (r: Int, g: Int, b: Int) {
        let renderer = DiagramRenderer(page: page, palette: palette)
        let bounds = renderer.contentBounds()
        let image = try #require(renderer.bitmap(scale: 1, padding: 0))
        let data = try #require(image.bitmapData)
        let x = Int(point.x - bounds.minX), y = Int(point.y - bounds.minY)
        let offset = y * image.bytesPerRow + x * (image.bitsPerPixel / 8)
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }

    let redBox = #"<mxCell id="a" style="fillColor=#FF0000;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="100" y="100" width="40" height="30" as="geometry"/></mxCell>"#

    @Test func contentBoundsCoverAllVisibleCells() throws {
        let p = try page(redBox + #"<mxCell id="b" vertex="1" parent="1"><mxGeometry x="-20" y="300" width="10" height="10" as="geometry"/></mxCell>"#)
        let bounds = DiagramRenderer(page: p, palette: .light).contentBounds()
        #expect(bounds.minX <= -20 && bounds.maxY >= 310 && bounds.maxX >= 140)
    }

    @Test func hiddenCellsDoNotCountForBounds() throws {
        let p = try page(redBox + #"<mxCell id="b" vertex="1" parent="1" visible="0"><mxGeometry x="900" y="900" width="10" height="10" as="geometry"/></mxCell>"#)
        #expect(DiagramRenderer(page: p, palette: .light).contentBounds().maxX < 500)
    }

    @Test func emptyDiagramHasEmptyBoundsAndNoBitmap() throws {
        let p = try page("")
        #expect(DiagramRenderer(page: p, palette: .light).contentBounds().isEmpty)
        #expect(DiagramRenderer(page: p, palette: .light).bitmap(scale: 1, padding: 10) == nil)
    }

    @Test func fillColorIsDrawnInsideTheShape() throws {
        let p = try page(redBox)
        let inside = try pixel(p, at: CGPoint(x: 120, y: 115))
        #expect(inside.r == 255 && inside.g == 0 && inside.b == 0)
    }

    @Test func everythingDrawnOnACanvasBackground() throws {
        let p = try page(redBox + #"<mxCell id="b" style="fillColor=#00FF00;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="300" y="100" width="10" height="10" as="geometry"/></mxCell>"#)
        let gap = try pixel(p, at: CGPoint(x: 200, y: 105), palette: .dark)
        let hex = CanvasBackground.dark.backgroundHex
        #expect(gap.r == Int((hex >> 16) & 0xFF) && gap.g == Int((hex >> 8) & 0xFF) && gap.b == Int(hex & 0xFF))
    }

    @Test func defaultFillFollowsThePalette() throws {
        let p = try page(#"<mxCell id="a" style="strokeColor=none;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="40" height="30" as="geometry"/></mxCell><mxCell id="b" style="fillColor=#0000FF;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="100" y="0" width="10" height="10" as="geometry"/></mxCell>"#)
        let sepia = try pixel(p, at: CGPoint(x: 20, y: 15), palette: .sepia)
        let hex = CanvasBackground.sepia.backgroundHex
        #expect(sepia.r == Int((hex >> 16) & 0xFF))
    }

    @Test func lightDarkFillResolvesPerPalette() throws {
        let box = #"<mxCell id="a" style="fillColor=light-dark(#FF0000,#0000FF);strokeColor=none;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="40" height="30" as="geometry"/></mxCell>"#
        let p = try page(box)
        let light = try pixel(p, at: CGPoint(x: 20, y: 15), palette: .light)
        let dark = try pixel(p, at: CGPoint(x: 20, y: 15), palette: .dark)
        #expect(light.r == 255 && light.b == 0)
        #expect(dark.b == 255 && dark.r == 0)
    }

    @Test func strokeIsDrawnOnTheOutline() throws {
        let p = try page(#"<mxCell id="a" style="fillColor=none;strokeColor=#FF0000;strokeWidth=4;" vertex="1" parent="1"><mxGeometry x="10" y="10" width="100" height="60" as="geometry"/></mxCell>"#)
        let onLine = try pixel(p, at: CGPoint(x: 60, y: 10))
        let inside = try pixel(p, at: CGPoint(x: 60, y: 40))
        #expect(onLine.r > 200 && onLine.g < 60)
        #expect(!(inside.r > 200 && inside.g < 60))
    }

    @Test func edgesAreDrawnBetweenShapes() throws {
        let p = try page("""
        <mxCell id="a" style="strokeColor=none;fillColor=none;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="40" height="40" as="geometry"/></mxCell>
        <mxCell id="b" style="strokeColor=none;fillColor=none;" vertex="1" parent="1"><mxGeometry x="200" y="0" width="40" height="40" as="geometry"/></mxCell>
        <mxCell id="e" style="strokeColor=#FF0000;strokeWidth=3;endArrow=none;" edge="1" parent="1" source="a" target="b"><mxGeometry relative="1" as="geometry"/></mxCell>
        """)
        let mid = try pixel(p, at: CGPoint(x: 120, y: 20))
        #expect(mid.r > 200 && mid.g < 60)
    }

    @Test func rotationTurnsTheShape() throws {
        let p = try page(#"<mxCell id="a" style="fillColor=#FF0000;strokeColor=none;rotation=90;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="20" as="geometry"/></mxCell><mxCell id="b" style="fillColor=#0000FF;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="200" y="200" width="10" height="10" as="geometry"/></mxCell>"#)
        // rotated 90° about (50,10): the bar now runs vertically through x = 50
        let vertical = try pixel(p, at: CGPoint(x: 50, y: 50))
        #expect(vertical.r == 255)
    }

    @Test func stencilShapesArePaintedWithTheirOwnColorsOrTheStyle() throws {
        let stencils = try #require(StencilLibrary(xml: Data("""
        <shapes name="mxgraph.t"><shape name="two" w="100" h="100" aspect="variable">
        <foreground><save/><fillcolor color="#0000FF"/><rect x="0" y="0" w="50" h="100"/><fill/><restore/><rect x="50" y="0" w="50" h="100"/><fill/></foreground>
        </shape></shapes>
        """.utf8)))
        let p = try page(#"<mxCell id="a" style="shape=mxgraph.t.two;fillColor=#FF0000;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="100" as="geometry"/></mxCell>"#)
        let renderer = DiagramRenderer(page: p, palette: .light, library: stencils)
        let image = try #require(renderer.bitmap(scale: 1, padding: 0))
        let data = try #require(image.bitmapData)
        func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let o = y * image.bytesPerRow + x * (image.bitsPerPixel / 8)
            return (Int(data[o]), Int(data[o + 1]), Int(data[o + 2]))
        }
        #expect(rgb(25, 50) == (0, 0, 255))   // the stencil's own fill color
        #expect(rgb(75, 50) == (255, 0, 0))   // no color in the stencil: the style's fill
    }

    @Test func unknownShapesStillDraw() throws {
        let p = try page(#"<mxCell id="a" style="shape=mxgraph.nothing.here;fillColor=#FF0000;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="60" height="60" as="geometry"/></mxCell>"#)
        let center = try pixel(p, at: CGPoint(x: 30, y: 30))
        #expect(center.r == 255)
    }

    @Test func textIsDrawn() throws {
        let p = try page(#"<mxCell id="a" value="HELLO" style="fillColor=none;strokeColor=none;fontColor=#000000;fontSize=30;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="200" height="60" as="geometry"/></mxCell>"#)
        let image = try #require(DiagramRenderer(page: p, palette: .light).bitmap(scale: 1, padding: 0))
        var dark = 0
        for y in 0..<60 { for x in 0..<200 where (image.colorAt(x: x, y: y)?.brightnessComponent ?? 1) < 0.5 { dark += 1 } }
        #expect(dark > 100)
    }

    /// Bounding box of dark pixels in a page rendered at 1× with no padding.
    func darkBox(_ page: DiagramPage) throws -> CGRect {
        let image = try #require(DiagramRenderer(page: page, palette: .light).bitmap(scale: 1, padding: 0))
        let data = try #require(image.bitmapData)
        var box = CGRect.null
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide {
                let offset = y * image.bytesPerRow + x * (image.bitsPerPixel / 8)
                if Int(data[offset]) < 100 { box = box.union(CGRect(x: x, y: y, width: 1, height: 1)) }
            }
        }
        return box
    }

    @Test func horizontalZeroTurnsTheLabelSideways() throws {
        let label = "MMMMMMMM"
        let upright = try page(#"<mxCell id="a" value="\#(label)" style="fillColor=none;strokeColor=none;fontColor=#000000;fontSize=20;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="40" height="200" as="geometry"/></mxCell>"#)
        let sideways = try page(#"<mxCell id="a" value="\#(label)" style="fillColor=none;strokeColor=none;fontColor=#000000;fontSize=20;horizontal=0;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="40" height="200" as="geometry"/></mxCell>"#)
        let flat = try darkBox(upright)
        let turned = try darkBox(sideways)
        #expect(flat.width > flat.height)
        #expect(turned.height > turned.width)
        #expect(turned.maxX <= 40)
    }

    @Test func hiddenAndCollapsedChildrenAreNotDrawn() throws {
        let p = try page(#"<mxCell id="g" style="fillColor=none;strokeColor=none;" vertex="1" parent="1" collapsed="1"><mxGeometry x="0" y="0" width="100" height="100" as="geometry"/></mxCell><mxCell id="c" style="fillColor=#FF0000;strokeColor=none;" vertex="1" parent="g"><mxGeometry x="10" y="10" width="50" height="50" as="geometry"/></mxCell>"#)
        let spot = try pixel(p, at: CGPoint(x: 30, y: 30))
        #expect(spot.r != 255 || spot.g != 0)
    }

    @Test func wholeCorpusRendersWithoutCrashing() throws {
        let bundle = Bundle(for: RendererBundleToken.self)
        let urls = bundle.urls(forResourcesWithExtension: "xml", subdirectory: nil) ?? []
        #expect(urls.count >= 100)
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).prefix(40) {
            let file = try DrawioReader.read(Data(contentsOf: url)).file
            for palette in [CanvasBackground.light, .dark] {
                let renderer = DiagramRenderer(page: file.pages[0], palette: palette)
                if renderer.contentBounds().isEmpty { continue }
                #expect(renderer.bitmap(scale: 0.25, padding: 0) != nil, "\(url.lastPathComponent)")
            }
        }
    }
}

private final class RendererBundleToken {}
