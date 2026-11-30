import AppKit
import Foundation
import Testing
@testable import Disegno

struct ThumbnailServiceTests {
    func file(_ width: Int, _ height: Int) throws -> DiagramFile {
        let xml = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" style="fillColor=#FF0000;" vertex="1" parent="1"><mxGeometry x="0" y="0" width="\#(width)" height="\#(height)" as="geometry"/></mxCell></root></mxGraphModel>"#
        return try DrawioReader.read(Data(xml.utf8)).file
    }

    @Test func producesAPNGThatFitsTheBox() throws {
        let data = try #require(ThumbnailService.png(for: file(1000, 400), palette: .light, fitting: CGSize(width: 320, height: 220)))
        let image = try #require(NSBitmapImageRep(data: data))
        #expect(image.pixelsWide <= 320 && image.pixelsHigh <= 220)
        #expect(image.pixelsWide == 320 || image.pixelsHigh == 220)
    }

    @Test func smallDiagramsAreNotEnlarged() throws {
        let data = try #require(ThumbnailService.png(for: file(40, 30), palette: .light, fitting: CGSize(width: 320, height: 220)))
        let image = try #require(NSBitmapImageRep(data: data))
        #expect(image.pixelsWide < 200 && image.pixelsHigh < 200)
    }

    @Test func usesThePalette() throws {
        let light = try #require(ThumbnailService.png(for: file(100, 100), palette: .light, fitting: CGSize(width: 100, height: 100)))
        let dark = try #require(ThumbnailService.png(for: file(100, 100), palette: .dark, fitting: CGSize(width: 100, height: 100)))
        #expect(light != dark)
    }

    @Test func emptyDiagramsHaveNoThumbnail() {
        #expect(ThumbnailService.png(for: DiagramFile.blank(), palette: .light, fitting: CGSize(width: 320, height: 220)) == nil)
    }
}
