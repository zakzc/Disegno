import AppKit
import Foundation
import Testing
@testable import Disegno

private final class VisualBundleToken {}

/// Manual aid: with `TEST_RUNNER_DISEGNO_RENDER=1` set, renders every template to a PNG
/// in the test host's temporary folder so it can be compared with draw.io by eye. Does nothing otherwise.
struct VisualCheckTests {
    @Test func renderCorpusToPNG() throws {
        guard ProcessInfo.processInfo.environment["DISEGNO_RENDER"] != nil else { return }
        let palette = CanvasBackground(rawValue: ProcessInfo.processInfo.environment["DISEGNO_PALETTE"] ?? "light") ?? .light
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("disegno-render-\(palette.rawValue)")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        print("RENDER_DIR", folder.path)

        let urls = Bundle(for: VisualBundleToken.self).urls(forResourcesWithExtension: "xml", subdirectory: nil) ?? []
        for url in urls {
            guard let file = try? DrawioReader.read(Data(contentsOf: url)).file, let page = file.pages.first else { continue }
            let renderer = DiagramRenderer(page: page, palette: palette)
            guard let bitmap = renderer.bitmap(scale: 1, padding: 20),
                  let png = bitmap.representation(using: .png, properties: [:]) else { continue }
            try png.write(to: folder.appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".png"))
        }
    }
}
