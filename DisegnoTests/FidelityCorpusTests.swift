import CoreGraphics
import Foundation
import Testing
@testable import Disegno

/// Every bundled template and preset must load cleanly and draw with shapes the renderer knows.
@MainActor
struct FidelityCorpusTests {
    private static var sources: [(name: String, data: Data)] {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "drawio", subdirectory: nil) ?? [])
        return urls.compactMap { url in (try? Data(contentsOf: url)).map { (url.lastPathComponent, $0) } }
    }

    @Test func theCorpusIsNotEmpty() {
        #expect(Self.sources.count >= 17)
    }

    @Test func everyFileLoadsWithoutWarnings() throws {
        for (name, data) in Self.sources {
            let result = try DrawioReader.read(data)
            #expect(result.warnings.isEmpty, "\(name): \(result.warnings)")
        }
    }

    @Test func everyShapeIsOneTheRendererKnows() throws {
        for (name, data) in Self.sources {
            let page = try #require(try DrawioReader.read(data).file.pages.first)
            for (id, cell) in page.model.cells where cell.kind == .vertex {
                let geometry = ShapeRegistry.geometry(for: cell.style, in: CGRect(x: 0, y: 0, width: 100, height: 60))
                #expect(geometry.isKnown, "\(name): cell \(id) uses shape \(cell.style["shape"] ?? cell.style.baseName ?? "?")")
            }
        }
    }

    @Test func everyFileDrawsSomething() throws {
        for (name, data) in Self.sources {
            let page = try #require(try DrawioReader.read(data).file.pages.first)
            let renderer = DiagramRenderer(page: page, palette: .light)
            #expect(!renderer.contentBounds().isEmpty, "\(name) has nothing to draw")
            #expect(renderer.bitmap(scale: 1, padding: 10) != nil, "\(name) did not render")
        }
    }
}
