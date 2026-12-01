import CoreGraphics
import Testing
@testable import Disegno

struct SnappingTests {
    let moving = CGRect(x: 0, y: 0, width: 40, height: 20)

    @Test func gridSnapRoundsToTheNearestLine() {
        #expect(Snapping.snapToGrid(14, size: 10) == 10)
        #expect(Snapping.snapToGrid(15, size: 10) == 20)
        #expect(Snapping.snapToGrid(-6, size: 10) == -10)
        #expect(Snapping.snapToGrid(7, size: 0) == 7)
    }

    @Test func movingSnapsTheLeadingEdgeToTheGrid() {
        let result = Snapping.move(moving, by: CGSize(width: 13, height: 27), others: [], gridSize: 10, guides: false, tolerance: 5)
        #expect(result.delta == CGSize(width: 10, height: 30))
        #expect(result.guides.isEmpty)
    }

    @Test func noGridMeansTheRawDelta() {
        let result = Snapping.move(moving, by: CGSize(width: 13, height: 27), others: [], gridSize: nil, guides: false, tolerance: 5)
        #expect(result.delta == CGSize(width: 13, height: 27))
    }

    @Test func leftEdgesAlignWithinTolerance() {
        let other = CGRect(x: 100, y: 200, width: 60, height: 30)
        let result = Snapping.move(moving, by: CGSize(width: 97, height: 0), others: [other], gridSize: nil, guides: true, tolerance: 5)
        #expect(result.delta.width == 100)
        #expect(result.guides.contains { $0.axis == .vertical && $0.position == 100 })
    }

    @Test func centersAlignToo() {
        let other = CGRect(x: 100, y: 200, width: 60, height: 30)   // center x = 130
        let result = Snapping.move(moving, by: CGSize(width: 108, height: 0), others: [other], gridSize: nil, guides: true, tolerance: 5)
        #expect(result.delta.width == 110)                           // center 20 + 110 = 130
        #expect(result.guides.contains { $0.axis == .vertical && $0.position == 130 })
    }

    @Test func rightEdgeAndHorizontalAlignment() {
        let other = CGRect(x: 100, y: 200, width: 60, height: 30)
        let result = Snapping.move(moving, by: CGSize(width: 0, height: 211), others: [other], gridSize: nil, guides: true, tolerance: 5)
        #expect(result.delta.height == 210)                          // moving bottom: 20 + 210 = 230 = other's bottom
        #expect(result.guides.contains { $0.axis == .horizontal && $0.position == 230 })
    }

    @Test func outsideTheToleranceNothingSnaps() {
        let other = CGRect(x: 100, y: 200, width: 60, height: 30)
        let result = Snapping.move(moving, by: CGSize(width: 70, height: 0), others: [other], gridSize: nil, guides: true, tolerance: 5)
        #expect(result.delta.width == 70 && result.guides.isEmpty)
    }

    @Test func guidesWinOverTheGridOnTheAxisTheyApplyTo() {
        let other = CGRect(x: 103, y: 200, width: 60, height: 30)
        let result = Snapping.move(moving, by: CGSize(width: 101, height: 13), others: [other], gridSize: 10, guides: true, tolerance: 5)
        #expect(result.delta.width == 103)                           // aligned, not grid-snapped
        #expect(result.delta.height == 10)                           // no guide on y: grid snap
    }

    @Test func guidesSpanBothShapes() {
        let other = CGRect(x: 100, y: 200, width: 60, height: 30)
        let result = Snapping.move(moving, by: CGSize(width: 100, height: 0), others: [other], gridSize: nil, guides: true, tolerance: 5)
        let guide = result.guides.first { $0.axis == .vertical }
        #expect(guide?.from == 0 && guide?.to == 230)
    }
}

struct ResizeTests {
    let box = CGRect(x: 100, y: 100, width: 80, height: 40)

    @Test func handlesSitOnTheBoundsAndTheRotationHandleAboveTheTop() {
        #expect(ResizeHandle.topLeft.position(in: box) == CGPoint(x: 100, y: 100))
        #expect(ResizeHandle.right.position(in: box) == CGPoint(x: 180, y: 120))
        #expect(ResizeHandle.bottom.position(in: box) == CGPoint(x: 140, y: 140))
        #expect(ResizeHandle.allCases.count == 8)
        #expect(ResizeHandle.rotationHandle(for: box, distance: 20) == CGPoint(x: 140, y: 80))
    }

    @Test func sideHandlesMoveOneEdge() {
        #expect(ResizeHandle.right.resized(box, to: CGPoint(x: 200, y: 500)) == CGRect(x: 100, y: 100, width: 100, height: 40))
        #expect(ResizeHandle.left.resized(box, to: CGPoint(x: 90, y: 0)) == CGRect(x: 90, y: 100, width: 90, height: 40))
        #expect(ResizeHandle.bottom.resized(box, to: CGPoint(x: 0, y: 170)) == CGRect(x: 100, y: 100, width: 80, height: 70))
        #expect(ResizeHandle.top.resized(box, to: CGPoint(x: 0, y: 90)) == CGRect(x: 100, y: 90, width: 80, height: 50))
    }

    @Test func cornerHandlesMoveTwoEdges() {
        #expect(ResizeHandle.bottomRight.resized(box, to: CGPoint(x: 220, y: 160)) == CGRect(x: 100, y: 100, width: 120, height: 60))
        #expect(ResizeHandle.topLeft.resized(box, to: CGPoint(x: 80, y: 90)) == CGRect(x: 80, y: 90, width: 100, height: 50))
    }

    @Test func shiftKeepsTheAspectRatioOnCorners() {
        let result = ResizeHandle.bottomRight.resized(box, to: CGPoint(x: 260, y: 150), keepAspect: true)
        #expect(abs(result.width / result.height - 2) < 0.0001)
        #expect(result.origin == box.origin)
    }

    @Test func shiftOnASideHandleScalesTheOtherDimensionAroundTheCenter() {
        let result = ResizeHandle.right.resized(box, to: CGPoint(x: 260, y: 0), keepAspect: true)
        #expect(result.width == 160 && result.height == 80)
        #expect(result.midY == box.midY)
    }

    @Test func optionResizesFromTheCenter() {
        let result = ResizeHandle.right.resized(box, to: CGPoint(x: 200, y: 0), fromCenter: true)
        #expect(result == CGRect(x: 80, y: 100, width: 120, height: 40))
        #expect(result.midX == box.midX)
    }

    @Test func shapesNeverGetSmallerThanTheMinimum() {
        let result = ResizeHandle.right.resized(box, to: CGPoint(x: 50, y: 0))
        #expect(result.width == 1 && result.minX == 100)
        let corner = ResizeHandle.topLeft.resized(box, to: CGPoint(x: 500, y: 500))
        #expect(corner.width >= 1 && corner.height >= 1 && corner.maxX == 180 && corner.maxY == 140)
    }

    @Test func theMovingEdgeSnapsToTheGrid() {
        let result = ResizeHandle.right.resized(box, to: CGPoint(x: 197, y: 0), gridSize: 10)
        #expect(result.maxX == 200)
    }
}

struct RotationTests {
    let center = CGPoint(x: 100, y: 100)

    @Test func angleIsMeasuredClockwiseFromStraightUp() {
        #expect(Rotation.angle(center: center, to: CGPoint(x: 100, y: 50)) == 0)
        #expect(Rotation.angle(center: center, to: CGPoint(x: 150, y: 100)) == 90)
        #expect(Rotation.angle(center: center, to: CGPoint(x: 100, y: 150)) == 180)
        #expect(Rotation.angle(center: center, to: CGPoint(x: 50, y: 100)) == 270)
    }

    @Test func shiftSnapsToFifteenDegrees() {
        let point = CGPoint(x: 100 + 50 * sin(17 * Double.pi / 180), y: 100 - 50 * cos(17 * Double.pi / 180))
        #expect(abs(Rotation.angle(center: center, to: point) - 17) < 0.0001)
        #expect(Rotation.angle(center: center, to: point, snap: true) == 15)
    }

    @Test func snappingWrapsAround360() {
        let point = CGPoint(x: 100 - 50 * sin(2 * Double.pi / 180), y: 100 - 50 * cos(2 * Double.pi / 180))   // 358°
        #expect(Rotation.angle(center: center, to: point, snap: true) == 0)
    }
}
