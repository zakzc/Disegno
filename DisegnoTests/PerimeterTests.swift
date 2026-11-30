import CoreGraphics
import Testing
@testable import Disegno

struct PerimeterTests {
    func close(_ a: CGPoint, _ b: CGPoint, _ tolerance: CGFloat = 0.01) -> Bool {
        return abs(a.x - b.x) < tolerance && abs(a.y - b.y) < tolerance
    }

    let box = CGRect(x: 0, y: 0, width: 100, height: 50)
    let square = CGRect(x: 0, y: 0, width: 100, height: 100)

    @Test func rectangleHitsTheSideFacingThePoint() {
        #expect(close(Perimeter.point(.rectangle, in: box, toward: CGPoint(x: 200, y: 25)), CGPoint(x: 100, y: 25)))
        #expect(close(Perimeter.point(.rectangle, in: box, toward: CGPoint(x: 50, y: -100)), CGPoint(x: 50, y: 0)))
        #expect(close(Perimeter.point(.rectangle, in: box, toward: CGPoint(x: 200, y: 100)), CGPoint(x: 100, y: 50)))
    }

    @Test func rectangleKeepsTheLineThroughTheCenter() {
        let p = Perimeter.point(.rectangle, in: box, toward: CGPoint(x: 150, y: 0))
        // direction from center (50,25) to (150,0) is (100,-25); it leaves the right side at x = 100
        #expect(close(p, CGPoint(x: 100, y: 25 - 12.5)))
    }

    @Test func ellipseUsesTheCurve() {
        #expect(close(Perimeter.point(.ellipse, in: square, toward: CGPoint(x: 200, y: 50)), CGPoint(x: 100, y: 50)))
        #expect(close(Perimeter.point(.ellipse, in: square, toward: CGPoint(x: 50, y: 200)), CGPoint(x: 50, y: 100)))
        let d = 50 + 50 * 0.70710678
        #expect(close(Perimeter.point(.ellipse, in: square, toward: CGPoint(x: 150, y: 150)), CGPoint(x: d, y: d)))
    }

    @Test func rhombusUsesTheDiamondEdges() {
        #expect(close(Perimeter.point(.rhombus, in: square, toward: CGPoint(x: 200, y: 50)), CGPoint(x: 100, y: 50)))
        #expect(close(Perimeter.point(.rhombus, in: square, toward: CGPoint(x: 200, y: 0)), CGPoint(x: 87.5, y: 37.5)))
    }

    @Test func triangleFollowsItsDirection() {
        #expect(close(Perimeter.point(.triangle(.east), in: square, toward: CGPoint(x: 200, y: 50)), CGPoint(x: 100, y: 50)))
        #expect(close(Perimeter.point(.triangle(.east), in: square, toward: CGPoint(x: -100, y: 50)), CGPoint(x: 0, y: 50)))
        #expect(close(Perimeter.point(.triangle(.north), in: square, toward: CGPoint(x: 50, y: -100)), CGPoint(x: 50, y: 0)))
        #expect(close(Perimeter.point(.triangle(.north), in: square, toward: CGPoint(x: 50, y: 300)), CGPoint(x: 50, y: 100)))
    }

    @Test func hexagonHasFlatTopAndPointedSides() {
        #expect(close(Perimeter.point(.hexagon, in: square, toward: CGPoint(x: 300, y: 50)), CGPoint(x: 100, y: 50)))
        #expect(close(Perimeter.point(.hexagon, in: square, toward: CGPoint(x: 50, y: -50)), CGPoint(x: 50, y: 0)))
    }

    @Test func pointAtTheCenterDoesNotCrash() {
        let center = CGPoint(x: 50, y: 25)
        for kind in [Perimeter.Kind.rectangle, .ellipse, .rhombus, .hexagon, .triangle(.east)] {
            #expect(Perimeter.point(kind, in: box, toward: center).x.isFinite)
        }
    }

    @Test func kindComesFromTheStyle() {
        #expect(Perimeter.Kind(style: Style("ellipse;")) == .ellipse)
        #expect(Perimeter.Kind(style: Style("shape=rhombus;")) == .rhombus)
        #expect(Perimeter.Kind(style: Style("rounded=1;")) == .rectangle)
        #expect(Perimeter.Kind(style: Style("triangle;direction=south;")) == .triangle(.south))
        #expect(Perimeter.Kind(style: Style("ellipse;perimeter=rectanglePerimeter;")) == .rectangle)
        #expect(Perimeter.Kind(style: Style("shape=hexagon;perimeter=hexagonPerimeter2;")) == .hexagon)
    }
}
