import Foundation
import Testing
@testable import Disegno

struct PNGImportTests {
    static let mxfile = #"<mxfile><diagram id="p" name="Page"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="a" value="Hi" vertex="1" parent="1"><mxGeometry x="10" y="20" width="80" height="40" as="geometry"/></mxCell></root></mxGraphModel></diagram></mxfile>"#

    static func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] {
        let length = UInt32(body.count)
        return withUnsafeBytes(of: length.bigEndian, Array.init) + Array(type.utf8) + body + [0, 0, 0, 0]
    }

    /// A PNG shell (no real pixels) with the given chunks between IHDR and IEND.
    static func png(_ chunks: [[UInt8]]) -> Data {
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let header = chunk("IHDR", [0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0])
        return Data(signature + header + chunks.flatMap { $0 } + chunk("IEND", []))
    }

    static func text(_ keyword: String, _ value: String) -> [UInt8] {
        chunk("tEXt", Array(keyword.utf8) + [0] + Array(value.utf8))
    }

    @Test func readsTheDiagramDrawioWrites() throws {
        // draw.io stores the mxfile percent-encoded.
        let encoded = try #require(Self.mxfile.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        let data = Self.png([Self.text("mxfile", encoded)])
        let content = try #require(PNGImport.drawioContent(in: data))
        let file = try DrawioReader.read(content).file
        #expect(file.pages.first?.model.cells["a"]?.geometry?.width == 80)
    }

    @Test func readsAnUnencodedValue() throws {
        let data = Self.png([Self.text("mxfile", Self.mxfile)])
        #expect(PNGImport.drawioContent(in: data) != nil)
    }

    @Test func readsAnITXtChunk() throws {
        // iTXt: keyword, 0, compression flag 0, method 0, language 0, translated keyword 0, text.
        let body = Array("mxfile".utf8) + [0, 0, 0, 0, 0] + Array(Self.mxfile.utf8)
        #expect(PNGImport.drawioContent(in: Self.png([Self.chunk("iTXt", body)])) != nil)
    }

    @Test func otherTextChunksAndPlainPNGsHaveNoDiagram() {
        #expect(PNGImport.drawioContent(in: Self.png([Self.text("Comment", "hello")])) == nil)
        #expect(PNGImport.drawioContent(in: Self.png([])) == nil)
    }

    @Test func notAPNGHasNoDiagram() {
        #expect(PNGImport.drawioContent(in: Data()) == nil)
        #expect(PNGImport.drawioContent(in: Data("hello world".utf8)) == nil)
    }

    @Test func aTruncatedPNGIsSafe() throws {
        let full = Self.png([Self.text("mxfile", Self.mxfile)])
        for cut in stride(from: 0, to: full.count, by: 7) {
            _ = PNGImport.drawioContent(in: full.prefix(cut))
        }
        // A chunk that claims more bytes than the file has.
        var lying = Data(full.prefix(33))
        lying.append(contentsOf: [0xFF, 0xFF, 0xFF, 0xF0] + Array("tEXt".utf8) + [1, 2, 3])
        #expect(PNGImport.drawioContent(in: lying) == nil)
    }
}
