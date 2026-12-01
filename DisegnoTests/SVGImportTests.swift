import AppKit
import Foundation
import Testing
@testable import Disegno

struct SVGImportTests {
    static let plain = ##"<svg xmlns="http://www.w3.org/2000/svg" width="120" height="80" viewBox="0 0 120 80"><rect width="120" height="80" fill="#ff0000"/></svg>"##

    /// An SVG the way draw.io writes it: the whole file escaped inside `content`.
    static func drawioSVG() -> Data {
        let mx = #"<mxfile><diagram id="p" name="Page"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" value="Hi &amp; bye" vertex="1" parent="1"><mxGeometry x="10" y="20" width="80" height="40" as="geometry"/></mxCell></root></mxGraphModel></diagram></mxfile>"#
        let escaped = mx.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        return Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="100" height="60" content="\#(escaped)"><g/></svg>"#.utf8)
    }

    @Test func aDrawioSVGGivesBackItsDiagram() throws {
        let content = try #require(SVGImport.drawioContent(in: Self.drawioSVG()))
        let file = try DrawioReader.read(content).file
        #expect(file.pages.first?.model.cells["a"]?.geometry?.width == 80)
        if case .text(let label)? = file.pages.first?.model.cells["a"]?.value { #expect(label == "Hi & bye") }
    }

    @Test func aPlainSVGHasNoContent() {
        #expect(SVGImport.drawioContent(in: Data(Self.plain.utf8)) == nil)
    }

    @Test func notXMLHasNoContent() {
        #expect(SVGImport.drawioContent(in: Data("hello".utf8)) == nil)
        #expect(SVGImport.drawioContent(in: Data()) == nil)
    }

    @Test func aContentAttributeThatIsNotDrawioIsIgnored() {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" content="just text"/>"#
        #expect(SVGImport.drawioContent(in: Data(svg.utf8)) == nil)
    }

    @Test func externalEntitiesAreNotLoaded() throws {
        let secret = FileManager.default.temporaryDirectory.appendingPathComponent("secret-\(UUID().uuidString).txt")
        try Data("TOPSECRET".utf8).write(to: secret)
        let svg = """
        <!DOCTYPE svg [<!ENTITY x SYSTEM "file://\(secret.path)">]>
        <svg xmlns="http://www.w3.org/2000/svg" content="&x;"/>
        """
        #expect(SVGImport.drawioContent(in: Data(svg.utf8)) == nil)
        let file = SVGImport.imageFile(from: Data(svg.utf8), title: "x")
        if let file {
            let text = String(data: try DrawioWriter.write(file, compressed: false), encoding: .utf8) ?? ""
            // The payload is base64 of the file as given; the entity was never resolved into the diagram.
            #expect(!text.contains("TOPSECRET"))
        }
    }

    @Test func aPlainSVGBecomesOneImageCellWithItsSize() throws {
        let file = try #require(SVGImport.imageFile(from: Data(Self.plain.utf8), title: "Logo"))
        let model = try #require(file.pages.first?.model)
        let cells = model.cells.values.filter { $0.kind == .vertex }
        #expect(cells.count == 1)
        let cell = try #require(cells.first)
        #expect(cell.style["shape"] == "image" && cell.style["image"]?.hasPrefix("data:image/svg+xml,") == true)
        #expect(cell.geometry?.width == 120 && cell.geometry?.height == 80)
        #expect(file.pages.first?.name == "Logo")
    }

    @Test func sizeFallsBackToTheViewBoxAndIsCapped() throws {
        let box = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 50 25"><rect width="50" height="25"/></svg>"#
        let small = try #require(SVGImport.imageFile(from: Data(box.utf8), title: "a"))
        #expect(small.pages[0].model.cells.values.first { $0.kind == .vertex }?.geometry?.width == 50)
        let huge = #"<svg xmlns="http://www.w3.org/2000/svg" width="40000" height="20000"><rect width="1" height="1"/></svg>"#
        let capped = try #require(SVGImport.imageFile(from: Data(huge.utf8), title: "b"))
        let g = try #require(capped.pages[0].model.cells.values.first { $0.kind == .vertex }?.geometry)
        #expect(g.width <= 1000 && g.height <= 1000 && abs(g.width / g.height - 2) < 0.01)
        let none = #"<svg xmlns="http://www.w3.org/2000/svg"><rect width="1" height="1"/></svg>"#
        let fallback = try #require(SVGImport.imageFile(from: Data(none.utf8), title: "c"))
        #expect(fallback.pages[0].model.cells.values.first { $0.kind == .vertex }?.geometry?.width == 200)
    }

    @Test func notSVGGivesNoImageFile() {
        #expect(SVGImport.imageFile(from: Data("<html/>".utf8), title: "x") == nil)
        #expect(SVGImport.imageFile(from: Data("junk".utf8), title: "x") == nil)
    }

    /// The macOS 26 check from the spec: `NSImage` draws SVG data, so no web view is needed.
    @Test func nsImageDrawsSVGData() throws {
        let image = try #require(NSImage(data: Data(Self.plain.utf8)))
        #expect(image.size.width > 0)
        let file = try #require(SVGImport.imageFile(from: Data(Self.plain.utf8), title: "Logo"))
        let renderer = DiagramRenderer(page: file.pages[0], palette: .light)
        let bitmap = try #require(renderer.bitmap(scale: 1, padding: 0))
        let color = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        #expect(color.redComponent > 0.8 && color.greenComponent < 0.3)
    }
}
