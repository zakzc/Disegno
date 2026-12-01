import AppKit
import Foundation
import PDFKit
import Testing
@testable import Disegno

struct ExportServiceTests {
    /// A (0,0,100,50) fill red, B (200,0,100,50), edge A→B; page grid attributes set.
    func sample() throws -> DiagramFile {
        let xml = """
        <mxfile><diagram id="p" name="Page"><mxGraphModel gridSize="10"><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="A" value="A" style="fillColor=#ff0000;strokeColor=none;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="B" value="B" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="e" edge="1" parent="1" source="A" target="B"><mxGeometry relative="1" as="geometry"/></mxCell>
        </root></mxGraphModel></diagram></mxfile>
        """
        return try DrawioReader.read(Data(xml.utf8)).file
    }

    func export(_ file: DiagramFile, _ options: ExportOptions, selection: Set<String> = []) throws -> Data {
        try ExportService.export(file, pageID: "p", selection: selection, palette: .light, options: options)
    }

    // MARK: .drawio

    @Test func drawioIsUncompressedByDefaultAndCompressedOnRequest() throws {
        let file = try sample()
        let plain = String(data: try export(file, ExportOptions(format: .drawio)), encoding: .utf8) ?? ""
        #expect(plain.contains("compressed=\"false\"") && plain.contains("<mxCell"))
        var options = ExportOptions(format: .drawio)
        options.compressed = true
        let packed = try export(file, options)
        #expect(!(String(data: packed, encoding: .utf8) ?? "").contains("<mxCell"))
        let back = try DrawioReader.read(packed).file
        #expect(back.pages[0].model.cells == file.pages[0].model.cells)
    }

    @Test func selectionOnlyKeepsTheSelectedShapesAndTheirEdges() throws {
        let file = try sample()
        var options = ExportOptions(format: .drawio)
        options.selectionOnly = true
        let only = try DrawioReader.read(try export(file, options, selection: ["A"])).file
        #expect(Set(only.pages[0].model.cells.keys).isSuperset(of: ["A"]) && only.pages[0].model.cells["B"] == nil && only.pages[0].model.cells["e"] == nil)
        let both = try DrawioReader.read(try export(file, options, selection: ["A", "B"])).file
        #expect(both.pages[0].model.cells["e"] != nil)
        // An empty selection exports the whole page.
        let all = try DrawioReader.read(try export(file, options, selection: [])).file
        #expect(all.pages[0].model.cells["B"] != nil)
    }

    // MARK: PNG

    @Test func pngSizeFollowsScaleAndBorder() throws {
        let file = try sample()
        var options = ExportOptions(format: .png)
        options.scale = 2
        options.border = 10
        let data = try export(file, options)
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
        let rep = try #require(NSBitmapImageRep(data: data))
        // Content is 300 × 50; border adds 10 on each side; scale 2.
        #expect(rep.pixelsWide == (300 + 20) * 2 && rep.pixelsHigh == (50 + 20) * 2)
    }

    @Test func transparentPNGHasNoBackground() throws {
        let file = try sample()
        var options = ExportOptions(format: .png)
        options.transparent = true
        options.border = 10
        let rep = try #require(NSBitmapImageRep(data: try export(file, options)))
        #expect(rep.colorAt(x: 1, y: 1)?.alphaComponent == 0)
        options.transparent = false
        let solid = try #require(NSBitmapImageRep(data: try export(file, options)))
        #expect(solid.colorAt(x: 1, y: 1)?.alphaComponent == 1)
    }

    @Test func selectionOnlyPNGIsSmaller() throws {
        let file = try sample()
        var options = ExportOptions(format: .png)
        options.border = 0
        options.selectionOnly = true
        let rep = try #require(NSBitmapImageRep(data: try export(file, options, selection: ["A"])))
        #expect(rep.pixelsWide == 100 && rep.pixelsHigh == 50)
    }

    @Test func anEmptyDiagramCannotBeExportedAsAPicture() {
        let empty = DiagramFile.blank()
        for format in [ExportOptions.Format.png, .pdf, .svg] {
            #expect(throws: ExportError.self) { try ExportService.export(empty, pageID: empty.pages[0].id, selection: [], palette: .light, options: ExportOptions(format: format)) }
        }
    }

    @Test func scaleAndBorderAreLimited() throws {
        let file = try sample()
        var options = ExportOptions(format: .png)
        options.scale = 1000
        options.border = -50
        let rep = try #require(NSBitmapImageRep(data: try export(file, options)))
        #expect(rep.pixelsWide <= 300 * 8 + 1 && rep.pixelsWide >= 300)
    }

    // MARK: PDF

    @Test func pdfIsOnePageTheSizeOfTheContentPlusBorder() throws {
        let file = try sample()
        var options = ExportOptions(format: .pdf)
        options.border = 10
        let data = try export(file, options)
        #expect(String(data: data.prefix(5), encoding: .ascii) == "%PDF-")
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount == 1)
        let box = try #require(document.page(at: 0)?.bounds(for: .mediaBox))
        #expect(abs(box.width - 320) < 0.5 && abs(box.height - 70) < 0.5)
    }

    // MARK: SVG

    @Test func svgReopensAsTheSameDiagram() throws {
        let file = try sample()
        let svg = try export(file, ExportOptions(format: .svg))
        let text = String(data: svg, encoding: .utf8) ?? ""
        #expect(text.hasPrefix("<?xml") && text.contains("<svg") && text.contains("<image"))
        let content = try #require(SVGImport.drawioContent(in: svg))
        let back = try DrawioReader.read(content).file
        #expect(back.pages[0].model.cells == file.pages[0].model.cells)
    }

    @Test func svgHasASizeAndIsWellFormedXML() throws {
        let svg = try export(try sample(), ExportOptions(format: .svg))
        let doc = try XMLDocument(data: svg, options: [.nodeLoadExternalEntitiesNever])
        let root = try #require(doc.rootElement())
        #expect(root.name == "svg" && root.attribute(forName: "width") != nil && root.attribute(forName: "viewBox") != nil)
    }

    @Test func svgOfASelectionEmbedsOnlyTheSelection() throws {
        var options = ExportOptions(format: .svg)
        options.selectionOnly = true
        let svg = try export(try sample(), options, selection: ["A"])
        let back = try DrawioReader.read(try #require(SVGImport.drawioContent(in: svg))).file
        #expect(back.pages[0].model.cells["B"] == nil && back.pages[0].model.cells["A"] != nil)
    }

    // MARK: Names and types

    @Test func eachFormatHasAnExtension() {
        #expect(ExportOptions.Format.allCases.map(\.fileExtension) == ["drawio", "svg", "png", "pdf"])
    }

    // MARK: Copy as image

    @Test func copyAsImagePutsAPNGOnThePasteboardData() throws {
        let data = try ExportService.pngForCopy(try sample(), pageID: "p", selection: ["A"], palette: .light)
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
        #expect(NSBitmapImageRep(data: data)?.pixelsWide ?? 0 >= 100)
    }
}
