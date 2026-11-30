import CoreGraphics
import Testing
@testable import Disegno

struct CanvasTransformTests {
    @Test func scaleStaysBetween5And800Percent() {
        #expect(CanvasTransform.clamped(0.001) == 0.05)
        #expect(CanvasTransform.clamped(100) == 8)
        #expect(CanvasTransform.clamped(1.5) == 1.5)
        let zoomedOut = CanvasTransform().scaled(by: 0.0001, around: .zero)
        let zoomedIn = CanvasTransform().scaled(by: 10_000, around: .zero)
        #expect(zoomedOut.scale == 0.05 && zoomedIn.scale == 8)
    }

    @Test func zoomKeepsThePointUnderThePointerFixed() {
        let start = CanvasTransform(scale: 1.5, offset: CGPoint(x: 30, y: -20))
        let anchor = CGPoint(x: 210, y: 140)
        let diagramPoint = CGPoint(x: (anchor.x - start.offset.x) / start.scale, y: (anchor.y - start.offset.y) / start.scale)
        let zoomed = start.scaled(by: 2.2, around: anchor)
        let after = CGPoint(x: zoomed.offset.x + diagramPoint.x * zoomed.scale, y: zoomed.offset.y + diagramPoint.y * zoomed.scale)
        #expect(abs(after.x - anchor.x) < 0.001 && abs(after.y - anchor.y) < 0.001)
    }

    @Test func zoomAtTheLimitDoesNotMoveTheView() {
        let atMax = CanvasTransform(scale: 8, offset: CGPoint(x: 5, y: 6))
        #expect(atMax.scaled(by: 2, around: CGPoint(x: 100, y: 100)) == atMax)
    }

    @Test func panMovesOnlyTheOffset() {
        let moved = CanvasTransform(scale: 2, offset: CGPoint(x: 1, y: 2)).panned(by: CGSize(width: 10, height: -4))
        #expect(moved == CanvasTransform(scale: 2, offset: CGPoint(x: 11, y: -2)))
    }

    @Test func fitCentersTheContentWithPadding() {
        let content = CGRect(x: 100, y: 100, width: 200, height: 100)
        let fitted = CanvasTransform.fit(content: content, in: CGSize(width: 400, height: 300))
        #expect(abs(fitted.scale - 1.52) < 0.0001)
        let center = CGPoint(x: fitted.offset.x + content.midX * fitted.scale, y: fitted.offset.y + content.midY * fitted.scale)
        #expect(abs(center.x - 200) < 0.001 && abs(center.y - 150) < 0.001)
    }

    @Test func fitNeverEnlargesBeyond200Percent() {
        let fitted = CanvasTransform.fit(content: CGRect(x: 0, y: 0, width: 10, height: 10), in: CGSize(width: 1000, height: 1000))
        #expect(fitted.scale == 2)
    }

    @Test func fitIsLimitedTo5Percent() {
        let fitted = CanvasTransform.fit(content: CGRect(x: 0, y: 0, width: 1_000_000, height: 1_000_000), in: CGSize(width: 800, height: 600))
        #expect(fitted.scale == 0.05)
    }

    @Test func fitOfNothingIsUntouched() {
        #expect(CanvasTransform.fit(content: .zero, in: CGSize(width: 800, height: 600)).isUntouched)
        #expect(CanvasTransform.fit(content: CGRect(x: 0, y: 0, width: 10, height: 10), in: .zero).isUntouched)
    }

    @Test func actualSizeIs100PercentAndCentered() {
        let content = CGRect(x: 50, y: 50, width: 100, height: 40)
        let view = CanvasTransform.actualSize(content: content, in: CGSize(width: 400, height: 300))
        #expect(view.scale == 1)
        #expect(view.offset.x + content.midX == 200 && view.offset.y + content.midY == 150)
    }

    @Test func percentIsRounded() {
        #expect(CanvasTransform(scale: 1.256).percent == 126)
        #expect(CanvasTransform(scale: 0.05).percent == 5)
    }

    @Test func untouchedOnlyForTheDefaultView() {
        #expect(CanvasTransform().isUntouched)
        #expect(!CanvasTransform(scale: 1, offset: CGPoint(x: 1, y: 0)).isUntouched)
    }

    @Test func viewAndDiagramPointsConvertBothWays() {
        let view = CanvasTransform(scale: 2, offset: CGPoint(x: 10, y: 20))
        let point = CGPoint(x: 7, y: 9)
        #expect(view.toView(point) == CGPoint(x: 24, y: 38))
        #expect(view.toDiagram(view.toView(point)) == point)
    }
}
