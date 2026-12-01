import CoreGraphics
import Testing
@testable import Disegno

@MainActor
struct MinimapTests {
    /// 400×200 content in a 200×100 panel with no margin: exactly half size.
    private let geometry = MinimapGeometry(content: CGRect(x: 100, y: 50, width: 400, height: 200), panel: CGSize(width: 200, height: 100), margin: 0)

    @Test func theContentFitsThePanelKeepingItsShape() {
        #expect(geometry.scale == 0.5)
        #expect(geometry.toPanel(CGPoint(x: 100, y: 50)) == .zero)
        #expect(geometry.toPanel(CGPoint(x: 500, y: 250)) == CGPoint(x: 200, y: 100))
    }

    @Test func aTallDiagramIsCenteredHorizontally() {
        let tall = MinimapGeometry(content: CGRect(x: 0, y: 0, width: 100, height: 400), panel: CGSize(width: 200, height: 100), margin: 0)
        #expect(tall.scale == 0.25)
        #expect(tall.toPanel(CGPoint(x: 50, y: 200)) == CGPoint(x: 100, y: 50))   // middle stays the middle
    }

    @Test func panelAndDiagramPointsConvertBothWays() {
        let point = CGPoint(x: 321, y: 77)
        let back = geometry.toDiagram(geometry.toPanel(point))
        #expect(abs(back.x - point.x) < 0.001 && abs(back.y - point.y) < 0.001)
    }

    @Test func theViewportIsShownInPanelCoordinates() {
        let rect = geometry.panelRect(for: CGRect(x: 100, y: 50, width: 200, height: 100))
        #expect(rect == CGRect(x: 0, y: 0, width: 100, height: 50))
    }

    @Test func aDragPointOutsideTheContentIsClamped() {
        #expect(geometry.diagramPoint(forPanelPoint: CGPoint(x: -50, y: 500)) == CGPoint(x: 100, y: 250))
        #expect(geometry.diagramPoint(forPanelPoint: CGPoint(x: 100, y: 50)) == CGPoint(x: 300, y: 150))
    }

    @Test func anEmptyDiagramDoesNotDivideByZero() {
        let empty = MinimapGeometry(content: .zero, panel: CGSize(width: 200, height: 100))
        #expect(empty.scale > 0 && empty.scale.isFinite)
        #expect(empty.toDiagram(CGPoint(x: 10, y: 10)).x.isFinite)
    }

    @Test func centeringMovesTheViewWithoutChangingTheZoom() {
        let model = CanvasViewModel()
        model.viewSize = CGSize(width: 800, height: 600)
        model.setContent(CGRect(x: 0, y: 0, width: 100, height: 100), savedView: CanvasTransform(scale: 2, offset: CGPoint(x: 5, y: 5)))
        model.center(on: CGPoint(x: 1000, y: 500))
        let center = model.transform.toView(CGPoint(x: 1000, y: 500))
        #expect(model.transform.scale == 2 && abs(center.x - 400) < 0.5 && abs(center.y - 300) < 0.5)
    }
}
