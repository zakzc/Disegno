import AppKit
import Foundation
import SwiftData
import Testing
@testable import Disegno

/// 1,000 cells open in under a second; a normal view draws within one 60 fps frame (16 ms) and the pointer stays responsive.
@MainActor
struct PerformanceTests {
    /// A 40×25 grid of labelled boxes, each joined to its right-hand neighbour by an edge (1,000 vertices, 975 edges).
    static func bigDiagram() -> String {
        var cells = ""
        for row in 0..<25 {
            for column in 0..<40 {
                let n = row * 40 + column
                cells += #"<mxCell id="v\#(n)" value="Box \#(n)" style="rounded=1;whiteSpace=wrap;html=1;fillColor=#dae8fc;strokeColor=#6c8ebf;" vertex="1" parent="1"><mxGeometry x="\#(column * 160)" y="\#(row * 90)" width="120" height="60" as="geometry"/></mxCell>"#
                if column < 39 {
                    cells += #"<mxCell id="e\#(n)" style="edgeStyle=orthogonalEdgeStyle;" edge="1" parent="1" source="v\#(n)" target="v\#(n + 1)"><mxGeometry relative="1" as="geometry"/></mxCell>"#
                }
            }
        }
        return #"<mxfile><diagram id="p" name="Big"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>"# + cells + "</root></mxGraphModel></diagram></mxfile>"
    }

    private func seconds(_ work: () throws -> Void) rethrows -> Double {
        let clock = ContinuousClock()
        let elapsed = try clock.measure(work)
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    }

    @Test func aThousandCellsOpenInUnderASecond() throws {
        let data = Data(Self.bigDiagram().utf8)
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let diagram = try store.create(title: "Big", file: try DrawioReader.read(data).file)
        var renderer: DiagramRenderer?
        let time = try seconds {
            let session = try DiagramSession(diagram: diagram, store: store, debounce: .seconds(60))
            renderer = DiagramRenderer(page: session.currentPage, palette: .light)
            _ = renderer?.contentBounds()
        }
        #expect(time < 1.0)
        #expect(renderer != nil)
    }

    @Test func aFrameOfAThousandCellsFitsTheFrameBudget() throws {
        let file = try DrawioReader.read(Data(Self.bigDiagram().utf8)).file
        let renderer = DiagramRenderer(page: file.pages[0], palette: .light)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: 1600, height: 1000, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // The whole diagram on screen at once (zoomed far out), then a typical view at 100%.
        let whole = renderer.contentBounds()
        func frame(_ visible: CGRect, scale: CGFloat) -> Double {
            context.saveGState()
            context.translateBy(x: 0, y: 1000)
            context.scaleBy(x: scale, y: -scale)   // like the canvas: y down
            defer { context.restoreGState() }
            return seconds { renderer.draw(in: context, visibleRect: visible) }
        }
        // The average of several frames, after one to warm the caches.
        func average(_ visible: CGRect, scale: CGFloat) -> Double {
            _ = frame(visible, scale: scale)
            return (0..<10).reduce(0) { total, _ in total + frame(visible, scale: scale) } / 10
        }
        let worst = average(whole, scale: 0.2)
        let zoomed = average(CGRect(x: 0, y: 0, width: 1600, height: 1000), scale: 1)
        #expect(zoomed < 0.016)
        // Everything on screen at once is still above one frame (about 28 ms, 35 fps); this guards against it getting worse.
        #expect(worst < 0.040)
    }

    @Test func hitTestingStaysFast() throws {
        let file = try DrawioReader.read(Data(Self.bigDiagram().utf8)).file
        let renderer = DiagramRenderer(page: file.pages[0], palette: .light)
        let time = seconds { for i in 0..<100 { _ = renderer.hitTest(CGPoint(x: 80 + Double(i) * 50, y: 30), tolerance: 4) } }
        #expect(time / 100 < 0.016)
    }
}
