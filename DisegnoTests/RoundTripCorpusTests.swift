import Foundation
import Testing
@testable import Disegno

private final class BundleToken {}

/// Every draw.io template (Apache 2.0, see `Corpus/LICENSE-drawio-templates.txt`) must survive
/// open → save → reopen with the same pages, cells, ids, styles, values and geometry.
struct RoundTripCorpusTests {
    static let files: [URL] = {
        let bundle = Bundle(for: BundleToken.self)
        let urls = bundle.urls(forResourcesWithExtension: "xml", subdirectory: nil) ?? []
        return urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }()

    @Test func corpusIsBundled() {
        #expect(Self.files.count >= 100)
    }

    @Test(arguments: RoundTripCorpusTests.files)
    func opensWithoutWarnings(url: URL) throws {
        let result = try DrawioReader.read(Data(contentsOf: url))
        #expect(!result.file.pages.isEmpty)
        #expect(result.warnings.isEmpty, "\(result.warnings)")
    }

    @Test(arguments: RoundTripCorpusTests.files)
    func roundTripsPlain(url: URL) throws {
        let original = try DrawioReader.read(Data(contentsOf: url)).file
        let written = try DrawioWriter.write(original, compressed: false)
        #expect(try DrawioReader.read(written).file == original)
    }

    @Test(arguments: RoundTripCorpusTests.files)
    func roundTripsCompressed(url: URL) throws {
        let original = try DrawioReader.read(Data(contentsOf: url)).file
        let written = try DrawioWriter.write(original, compressed: true)
        #expect(try DrawioReader.read(written).file == original)
    }
}
