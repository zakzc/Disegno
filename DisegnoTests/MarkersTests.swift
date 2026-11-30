import CoreGraphics
import Testing
@testable import Disegno

struct MarkersTests {
    let from = CGPoint(x: 0, y: 0)
    let tip = CGPoint(x: 100, y: 0)

    func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) < tolerance }

    @Test func namesMapToKinds() {
        #expect(Marker.Kind(name: "classic") == .classic)
        #expect(Marker.Kind(name: "classicThin") == .classicThin)
        #expect(Marker.Kind(name: "block") == .block)
        #expect(Marker.Kind(name: "blockThin") == .blockThin)
        #expect(Marker.Kind(name: "open") == .open)
        #expect(Marker.Kind(name: "openThin") == .openThin)
        #expect(Marker.Kind(name: "oval") == .oval)
        #expect(Marker.Kind(name: "diamond") == .diamond)
        #expect(Marker.Kind(name: "diamondThin") == .diamondThin)
        #expect(Marker.Kind(name: "none") == nil)
        #expect(Marker.Kind(name: "somethingElse") == nil)
        #expect(Marker.Kind(name: nil) == nil)
    }

    @Test func classicPointsAtTheTipAndShortensTheLine() throws {
        let marker = try #require(Marker.make(.classic, tip: tip, from: from, size: 6, strokeWidth: 1))
        let box = marker.path.boundingBoxOfPath
        #expect(near(box.maxX, 100 - 1.118))
        #expect(marker.isFilled)
        #expect(near(marker.lineEnd.x, 100 - 1.118 - 7 * 0.75))
        #expect(near(marker.lineEnd.y, 0))
    }

    @Test func blockHasNoNotchAndEndsTheLineAtItsBase() throws {
        let marker = try #require(Marker.make(.block, tip: tip, from: from, size: 6, strokeWidth: 1))
        #expect(near(marker.lineEnd.x, 100 - 1.118 - 7))
        #expect(marker.isFilled)
    }

    @Test func thinVariantsAreNarrower() throws {
        let normal = try #require(Marker.make(.block, tip: tip, from: from, size: 6, strokeWidth: 1))
        let thin = try #require(Marker.make(.blockThin, tip: tip, from: from, size: 6, strokeWidth: 1))
        #expect(thin.path.boundingBoxOfPath.height < normal.path.boundingBoxOfPath.height)
    }

    @Test func openArrowIsNotFilled() throws {
        let marker = try #require(Marker.make(.open, tip: tip, from: from, size: 6, strokeWidth: 1))
        #expect(!marker.isFilled)
        #expect(marker.path.boundingBoxOfPath.maxX <= 100)
    }

    @Test func ovalIsACircleCenteredBehindTheTip() throws {
        let marker = try #require(Marker.make(.oval, tip: tip, from: from, size: 6, strokeWidth: 1))
        let box = marker.path.boundingBoxOfPath
        #expect(near(box.width, box.height))
        #expect(box.maxX <= 100.01)
        #expect(near(box.midY, 0))
    }

    @Test func diamondIsSymmetricAboutTheLine() throws {
        let marker = try #require(Marker.make(.diamond, tip: tip, from: from, size: 6, strokeWidth: 1))
        let box = marker.path.boundingBoxOfPath
        #expect(near(box.midY, 0))
        #expect(box.maxX <= 100.01)
    }

    @Test func markerRotatesWithTheLine() throws {
        let marker = try #require(Marker.make(.classic, tip: CGPoint(x: 0, y: 100), from: .zero, size: 6, strokeWidth: 1))
        let box = marker.path.boundingBoxOfPath
        #expect(near(box.maxY, 100 - 1.118))
        #expect(marker.lineEnd.y < 100)
    }

    @Test func zeroLengthLinesGiveNoMarker() {
        #expect(Marker.make(.classic, tip: tip, from: tip, size: 6, strokeWidth: 1) == nil)
    }

    @Test func largerSizesGiveLargerMarkers() throws {
        let small = try #require(Marker.make(.classic, tip: tip, from: from, size: 6, strokeWidth: 1))
        let large = try #require(Marker.make(.classic, tip: tip, from: from, size: 12, strokeWidth: 1))
        #expect(large.path.boundingBoxOfPath.width > small.path.boundingBoxOfPath.width)
    }
}
