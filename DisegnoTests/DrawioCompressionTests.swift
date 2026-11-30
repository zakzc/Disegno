import Testing
@testable import Disegno

struct DrawioCompressionTests {
    /// Produced independently with Python (`urllib.parse.quote` → raw deflate → Base64),
    /// which mirrors `Graph.compress` in draw.io.
    static let sampleXML = #"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="2" value="Héllo &amp; Wörld" style="rounded=1;" vertex="1" parent="1"><mxGeometry x="40" y="40" width="120" height="60" as="geometry"/></mxCell></root></mxGraphModel>"#
    static let sampleCompressed = "jZHBDsIgDIafpncEs8SjQ50Xz55JaMaSbiyM6fb2MkCXHZZ4IGn79/vTFhCynSqnevOwGgnEFYR01voUtZNEIuCs0SAuwDkLD/htRz1ElfXKYef/AXgCXopGTJU7SAHnE5GFhS1U24MoQ/xchLJwpBMz+Jky4+zYaVwsD7E3WqLzOO2OFUt5pgpti97NoSUDxzQ1m7fpu9HeZD4vxgw2tcmmRa6pIeX1z3g9QQjyFb7peu2obT7jAw=="

    @Test func decompressesARealDrawioPage() throws {
        #expect(try DrawioCompression.decompress(Self.sampleCompressed) == Self.sampleXML)
    }

    @Test func decompressIgnoresSurroundingWhitespace() throws {
        let padded = "\n  \(Self.sampleCompressed)  \n"
        #expect(try DrawioCompression.decompress(padded) == Self.sampleXML)
    }

    @Test func compressedOutputRoundTrips() throws {
        let packed = try DrawioCompression.compress(Self.sampleXML)
        #expect(try DrawioCompression.decompress(packed) == Self.sampleXML)
    }

    @Test func compressMatchesTheReferenceEncoding() throws {
        // Deflate output may differ between encoders, so check the decoded bytes of both agree.
        let ours = try DrawioCompression.compress(Self.sampleXML)
        let theirs = Self.sampleCompressed
        #expect(try DrawioCompression.decompress(ours) == DrawioCompression.decompress(theirs))
    }

    @Test func roundTripsEmptyAndUnicodeText() throws {
        for text in ["", "ñ ü 日本語 🙂 <a b=\"c\"/>", String(repeating: "abc ", count: 5000)] {
            #expect(try DrawioCompression.decompress(DrawioCompression.compress(text)) == text)
        }
    }

    @Test func rejectsBadBase64() {
        #expect(throws: DrawioCompression.Failure.invalidBase64) {
            try DrawioCompression.decompress("not base64 !!!")
        }
    }

    @Test func rejectsValidBase64ThatIsNotDeflate() {
        #expect(throws: DrawioCompression.Failure.invalidDeflate) {
            try DrawioCompression.decompress("AAECAwQFBgcICQoLDA0ODw==")
        }
    }

    @Test func refusesToInflatePastTheSizeLimit() throws {
        let bomb = try DrawioCompression.compress(String(repeating: "a", count: 100_000))
        #expect(throws: DrawioCompression.Failure.tooLarge) {
            try DrawioCompression.decompress(bomb, maxOutputBytes: 1_000)
        }
        #expect(try DrawioCompression.decompress(bomb, maxOutputBytes: 1_000_000).count == 100_000)
    }
}
