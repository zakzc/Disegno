import Foundation
import Testing
@testable import Disegno

struct DrawioWriterTests {
    func roundTrip(_ file: DiagramFile, compressed: Bool = false) throws -> DiagramFile {
        let data = try DrawioWriter.write(file, compressed: compressed)
        let result = try DrawioReader.read(data)
        #expect(result.warnings.isEmpty)
        return result.file
    }

    func source() throws -> DiagramFile {
        try DrawioReader.read(Data(DrawioReaderTests.twoPages.utf8)).file
    }

    @Test func plainWriteReparsesToTheSameFile() throws {
        let original = try source()
        #expect(try roundTrip(original) == original)
    }

    @Test func compressedWriteReparsesToTheSameFile() throws {
        let original = try source()
        #expect(try roundTrip(original, compressed: true) == original)
    }

    @Test func compressedOutputHidesTheXMLAndSetsTheFlag() throws {
        let data = try DrawioWriter.write(source(), compressed: true)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains(#"compressed="true""#))
        #expect(!text.contains("<mxCell"))
    }

    @Test func plainOutputIsReadableXML() throws {
        let text = try String(decoding: DrawioWriter.write(source(), compressed: false), as: UTF8.self)
        #expect(text.contains(#"compressed="false""#))
        #expect(text.contains("<mxCell"))
        #expect(text.contains(#"style="rounded=1;fillColor=#dae8fc;""#))
    }

    @Test func keepsObjectWrappersAndUnknownAttributes() throws {
        let xml = #"<mxfile keep="1"><diagram id="d" name="D" odd="y"><mxGraphModel zz="9"><root><mxCell id="0"/><mxCell id="1" parent="0"/><UserObject label="L" a="1" id="5"><mxCell style="s=1;" vertex="1" parent="1" extra="e"><mxGeometry width="3" height="4" as="geometry"/></mxCell></UserObject></root></mxGraphModel></diagram></mxfile>"#
        let original = try DrawioReader.read(Data(xml.utf8)).file
        #expect(try roundTrip(original) == original)
    }

    @Test func escapesSpecialCharactersInValues() throws {
        var file = try source()
        let text = "<b>a & \"b\"</b>\nline2\ttab"
        file.pages[0].model.cells["2"]?.value = .text(text)
        let back = try roundTrip(file)
        #expect(back.pages[0].model.cells["2"]?.value == .text(text))
    }

    @Test func writesWholeNumbersWithoutDecimals() throws {
        let text = try String(decoding: DrawioWriter.write(source(), compressed: false), as: UTF8.self)
        #expect(text.contains(#"width="120""#))
        #expect(text.contains(#"x="240.5""#))
    }

    @Test func preservesSiblingOrder() throws {
        var file = try source()
        file.pages[0].model.childOrder["1"] = ["4", "2", "3"]
        #expect(try roundTrip(file).pages[0].model.childOrder["1"] == ["4", "2", "3"])
    }
}
