import CoreGraphics
import Testing
@testable import Disegno

@MainActor
struct CanvasViewModelTests {
    let content = CGRect(x: 100, y: 100, width: 200, height: 100)
    let view = CGSize(width: 400, height: 300)

    private func model(untouched: Bool = true) -> CanvasViewModel {
        let model = CanvasViewModel()
        model.viewSize = view
        model.setContent(content, savedView: untouched ? CanvasTransform() : CanvasTransform(scale: 3, offset: CGPoint(x: 7, y: 8)))
        return model
    }

    @Test func aNewDiagramIsFittedWhenItOpens() {
        let m = model()
        #expect(m.transform == CanvasTransform.fit(content: content, in: view))
    }

    @Test func aSavedViewIsRestoredAsIs() {
        let m = model(untouched: false)
        #expect(m.transform == CanvasTransform(scale: 3, offset: CGPoint(x: 7, y: 8)))
    }

    @Test func fitWaitsForTheViewSizeWhenItIsNotKnownYet() {
        let m = CanvasViewModel()
        m.setContent(content, savedView: CanvasTransform())
        #expect(m.transform.isUntouched)
        m.viewSize = view
        #expect(m.transform == CanvasTransform.fit(content: content, in: view))
    }

    @Test func restoringOrFittingOnOpenDoesNotCountAsAUserChange() {
        var changes: [CanvasTransform] = []
        let m = CanvasViewModel()
        m.onChange = { changes.append($0) }
        m.viewSize = view
        m.setContent(content, savedView: CanvasTransform())
        #expect(changes.isEmpty)
    }

    @Test func zoomInAndOutStepByAQuarterAroundTheCenter() {
        let m = model()
        let center = CGPoint(x: view.width / 2, y: view.height / 2)
        let before = m.transform
        let anchored = m.transform.toDiagram(center)
        m.zoomIn()
        #expect(abs(m.transform.scale - before.scale * 1.25) < 0.0001)
        let after = m.transform.toView(anchored)
        #expect(abs(after.x - center.x) < 0.001 && abs(after.y - center.y) < 0.001)
        m.zoomOut()
        #expect(abs(m.transform.scale - before.scale) < 0.0001)
    }

    @Test func zoomingStopsAtTheLimits() {
        let m = model()
        for _ in 0..<60 { m.zoomIn() }
        #expect(m.transform.scale == CanvasTransform.maxScale)
        for _ in 0..<200 { m.zoomOut() }
        #expect(m.transform.scale == CanvasTransform.minScale)
    }

    @Test func userActionsReportTheNewView() {
        var changes: [CanvasTransform] = []
        let m = model()
        m.onChange = { changes.append($0) }
        m.zoomIn()
        m.pan(by: CGSize(width: 10, height: 0))
        m.actualSize()
        m.fit()
        #expect(changes.count == 4)
        #expect(changes.last == m.transform)
    }

    @Test func zoomAroundThePointerKeepsThePointFixed() {
        let m = model()
        let pointer = CGPoint(x: 120, y: 90)
        let anchored = m.transform.toDiagram(pointer)
        m.zoom(by: 1.7, around: pointer)
        let after = m.transform.toView(anchored)
        #expect(abs(after.x - pointer.x) < 0.001 && abs(after.y - pointer.y) < 0.001)
    }

    @Test func actualSizeIs100PercentCentered() {
        let m = model()
        m.actualSize()
        #expect(m.transform == CanvasTransform.actualSize(content: content, in: view))
    }

    @Test func fitOnAnEmptyDiagramLeavesTheViewAlone() {
        let m = CanvasViewModel()
        m.viewSize = view
        m.setContent(.zero, savedView: CanvasTransform())
        m.fit()
        #expect(m.transform.isUntouched)
    }

    @Test func visibleRectIsTheViewInDiagramCoordinates() {
        let m = model()
        let rect = m.visibleDiagramRect
        let topLeft = m.transform.toDiagram(.zero)
        #expect(abs(rect.minX - topLeft.x) < 0.001 && abs(rect.width - view.width / m.transform.scale) < 0.001)
    }
}
