import CoreGraphics
import Testing
@testable import Disegno

struct ShapeRegistryTests {
    let rect = CGRect(x: 10, y: 20, width: 100, height: 60)

    func shape(_ style: String) -> ShapeGeometry {
        ShapeRegistry.geometry(for: Style(style), in: rect)
    }

    @Test func emptyStyleIsARectangle() {
        let result = shape("")
        #expect(result.isKnown)
        #expect(result.fill.boundingBoxOfPath == rect)
        #expect(result.fill.contains(CGPoint(x: 11, y: 21)))
    }

    @Test func roundedRectangleCutsTheCorners() {
        let result = shape("rounded=1;")
        #expect(result.fill.boundingBoxOfPath == rect)
        #expect(!result.fill.contains(CGPoint(x: 10.5, y: 20.5)))
        #expect(result.fill.contains(CGPoint(x: 60, y: 50)))
    }

    @Test func arcSizeChangesTheRadius() {
        let small = shape("rounded=1;arcSize=5;")
        let large = shape("rounded=1;arcSize=40;")
        #expect(small.fill.contains(CGPoint(x: 13, y: 23)))
        #expect(!large.fill.contains(CGPoint(x: 13, y: 23)))
    }

    @Test func ellipseFillsItsBoundsOnly() {
        let result = shape("ellipse;")
        #expect(result.fill.contains(CGPoint(x: 60, y: 50)))
        #expect(!result.fill.contains(CGPoint(x: 11, y: 21)))
        #expect(result.fill.boundingBoxOfPath.width == 100)
    }

    @Test func rhombusTouchesTheMiddleOfEachSide() {
        let result = shape("rhombus;")
        #expect(result.fill.contains(CGPoint(x: 60, y: 50)))
        #expect(!result.fill.contains(CGPoint(x: 15, y: 25)))
    }

    @Test func triangleFollowsItsDirection() {
        let east = shape("triangle;direction=east;")
        #expect(east.fill.contains(CGPoint(x: 20, y: 50)))
        #expect(!east.fill.contains(CGPoint(x: 105, y: 25)))
        let north = shape("triangle;direction=north;")
        #expect(north.fill.contains(CGPoint(x: 60, y: 75)))
        #expect(!north.fill.contains(CGPoint(x: 12, y: 25)))
    }

    @Test func shapeKeyWinsOverTheBaseName() {
        #expect(shape("rhombus;shape=ellipse;").fill.contains(CGPoint(x: 20, y: 35)))
    }

    @Test func hexagonParallelogramAndTrapezoidAreKnown() {
        for name in ["hexagon", "parallelogram", "trapezoid", "step", "card", "cloud", "actor", "document", "note", "callout", "cylinder", "swimlane", "process", "doubleEllipse", "line", "text", "image", "arrow"] {
            let result = shape("shape=\(name);")
            #expect(result.isKnown, "\(name)")
            #expect(!result.fill.boundingBoxOfPath.isEmpty || name == "line" || name == "text", "\(name)")
        }
    }

    @Test func cylinderHasATopArcLine() {
        #expect(!shape("shape=cylinder;").lines.isEmpty)
    }

    @Test func processAddsTwoVerticalBars() {
        #expect(shape("shape=process;").lines.count == 2)
    }

    @Test func doubleEllipseHasAnInnerRing() {
        #expect(!shape("shape=doubleEllipse;").lines.isEmpty)
    }

    @Test func unknownShapesFallBackToARectangleAndAreFlagged() {
        let result = shape("shape=mxgraph.aws4.lambda;")
        #expect(!result.isKnown)
        #expect(result.fill.boundingBoxOfPath == rect)
    }

    @Test func swimlaneHeaderHeightComesFromStartSize() {
        let result = shape("swimlane;startSize=20;")
        #expect(result.headerHeight == 20)
        #expect(shape("swimlane;").headerHeight == 23)
    }

    @Test func partialRectangleStrokesOnlyTheEnabledSides() {
        let all = shape("shape=partialRectangle;")
        #expect(all.isKnown && all.lines.count == 4 && !all.strokesOutline)
        let some = shape("shape=partialRectangle;top=0;right=0;")
        #expect(some.lines.count == 2)
        #expect(some.fill.boundingBoxOfPath == rect)
        #expect(shape("shape=partialRectangle;top=0;left=0;bottom=0;right=0;").lines.isEmpty)
    }

    @Test func ordinaryShapesStrokeTheirOutline() {
        #expect(shape("ellipse;").strokesOutline)
    }
}
