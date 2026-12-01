import CoreGraphics

/// The outline of a shape for a given size, plus extra stroke-only lines.
struct ShapeGeometry {
    /// Filled and stroked.
    var fill: CGPath
    /// Stroked only (cylinder rim, process bars, note fold, swimlane header line…).
    var lines: [CGPath] = []
    /// `false` when the style names a shape this app cannot draw; a rectangle is drawn instead.
    var isKnown = true
    /// Swimlane header size (`startSize`), `nil` for other shapes.
    var headerHeight: CGFloat?
    var hasHorizontalHeader = true
    /// `false` when only `lines` are stroked (`partialRectangle`).
    var strokesOutline = true
    /// Set for stencil shapes: painted piece by piece instead of `fill` and `lines`.
    var stencilPrimitives: [StencilPrimitive]?
}

/// Built-in shapes as `CGPath` builders (ports of `mxRectangleShape`, `mxEllipse`, `mxRhombus`, …).
enum ShapeRegistry {
    private static let kappa: CGFloat = 0.5522847498

    static func geometry(for style: Style, in rect: CGRect, library: StencilLibrary = .shared) -> ShapeGeometry {
        let explicit = style["shape"]
        let name = explicit ?? style.baseName ?? "rectangle"

        if let explicit, explicit.lowercased().hasPrefix("mxgraph."), let stencil = library.stencil(named: explicit) {
            var result = ShapeGeometry(fill: stencil.outline(in: rect))
            result.stencilPrimitives = stencil.primitives(in: rect)
            return result
        }

        switch name {
        case "rectangle", "rect", "label", "image", "text", "group", "icon", "ext", "edgeLabel", "table", "tableRow":
            return ShapeGeometry(fill: rectangle(rect, style))
        case "ellipse":
            return ShapeGeometry(fill: CGPath(ellipseIn: rect, transform: nil))
        case "partialRectangle":
            var sides: [CGPath] = []
            for (key, from, to) in [
                ("top", CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY)),
                ("right", CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)),
                ("bottom", CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)),
                ("left", CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)),
            ] where style[key] != "0" {
                let side = CGMutablePath()
                side.move(to: from)
                side.addLine(to: to)
                sides.append(side)
            }
            var result = ShapeGeometry(fill: CGPath(rect: rect, transform: nil), lines: sides)
            result.strokesOutline = false
            return result
        case "doubleEllipse":
            let margin = min(4, min(rect.width, rect.height) / 2)
            let inner = CGPath(ellipseIn: rect.insetBy(dx: margin, dy: margin), transform: nil)
            return ShapeGeometry(fill: CGPath(ellipseIn: rect, transform: nil), lines: [inner])
        case "rhombus":
            return ShapeGeometry(fill: polygon([
                (0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5),
            ], in: rect))
        case "triangle":
            return ShapeGeometry(fill: triangle(rect, direction: style["direction"] ?? "east"))
        case "hexagon":
            let size = fraction(style["size"], default: 0.25, max: 0.5)
            return ShapeGeometry(fill: polygon([
                (size, 0), (1 - size, 0), (1, 0.5), (1 - size, 1), (size, 1), (0, 0.5),
            ], in: rect))
        case "parallelogram":
            let size = fraction(style["size"], default: 0.25, max: 1)
            return ShapeGeometry(fill: polygon([(size, 0), (1, 0), (1 - size, 1), (0, 1)], in: rect))
        case "trapezoid":
            let size = fraction(style["size"], default: 0.2, max: 0.5)
            return ShapeGeometry(fill: polygon([(size, 0), (1 - size, 0), (1, 1), (0, 1)], in: rect))
        case "step":
            let size = fraction(style["size"], default: 0.25, max: 1)
            return ShapeGeometry(fill: polygon([
                (0, 0), (1 - size, 0), (1, 0.5), (1 - size, 1), (0, 1), (size, 0.5),
            ], in: rect))
        case "card":
            let s = absoluteSize(style["size"], default: 30, in: rect)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: rect.minX + s, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + s))
            path.closeSubpath()
            return ShapeGeometry(fill: path)
        case "note":
            let s = absoluteSize(style["size"], default: 30, in: rect)
            let path = CGMutablePath()
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX - s, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + s))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            let fold = CGMutablePath()
            fold.move(to: CGPoint(x: rect.maxX - s, y: rect.minY))
            fold.addLine(to: CGPoint(x: rect.maxX - s, y: rect.minY + s))
            fold.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + s))
            return ShapeGeometry(fill: path, lines: [fold])
        case "callout":
            let pointer = min(30, rect.height / 2)
            let body = rect.maxY - pointer
            let path = CGMutablePath()
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: body))
            path.addLine(to: CGPoint(x: rect.midX + 10, y: body))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX - 10, y: body))
            path.addLine(to: CGPoint(x: rect.minX, y: body))
            path.closeSubpath()
            return ShapeGeometry(fill: path)
        case "document":
            return ShapeGeometry(fill: document(rect))
        case "cloud":
            return ShapeGeometry(fill: cloud(rect))
        case "actor", "umlActor":
            return ShapeGeometry(fill: actor(rect))
        case "cylinder", "cylinder2", "cylinder3":
            return cylinder(rect)
        case "process":
            let size = fraction(style["size"], default: 0.1, max: 0.5)
            let bars = CGMutablePath()
            for x in [rect.minX + rect.width * size, rect.maxX - rect.width * size] {
                bars.move(to: CGPoint(x: x, y: rect.minY))
                bars.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            return ShapeGeometry(fill: CGPath(rect: rect, transform: nil), lines: bars.splitSubpaths())
        case "swimlane":
            return swimlane(rect, style)
        case "line":
            let line = CGMutablePath()
            line.move(to: CGPoint(x: rect.minX, y: rect.midY))
            line.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return ShapeGeometry(fill: CGMutablePath(), lines: [line])
        case "arrow", "singleArrow":
            return ShapeGeometry(fill: polygon([
                (0, 0.3), (0.6, 0.3), (0.6, 0), (1, 0.5), (0.6, 1), (0.6, 0.7), (0, 0.7),
            ], in: rect))
        default:
            // A style token that is not a shape (a named style) is just a rectangle.
            // An explicit `shape=` we do not know is flagged, so a marker can be drawn.
            return ShapeGeometry(fill: rectangle(rect, style), isKnown: explicit == nil)
        }
    }

    // MARK: Builders

    private static func rectangle(_ rect: CGRect, _ style: Style) -> CGPath {
        guard style["rounded"] == "1" else { return CGPath(rect: rect, transform: nil) }
        let arc = Double(style["arcSize"] ?? "") ?? 15
        let radius: CGFloat
        if style["absoluteArcSize"] == "1" {
            radius = CGFloat(arc)
        } else {
            radius = min(rect.width, rect.height) * CGFloat(arc) / 100
        }
        let clamped = max(0, min(radius, min(rect.width, rect.height) / 2))
        return CGPath(roundedRect: rect, cornerWidth: clamped, cornerHeight: clamped, transform: nil)
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)], in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: rect.minX + point.0 * rect.width, y: rect.minY + point.1 * rect.height)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private static func triangle(_ rect: CGRect, direction: String) -> CGPath {
        switch direction {
        case "west": polygon([(1, 0), (1, 1), (0, 0.5)], in: rect)
        case "north": polygon([(0.5, 0), (0, 1), (1, 1)], in: rect)
        case "south": polygon([(0, 0), (1, 0), (0.5, 1)], in: rect)
        default: polygon([(0, 0), (0, 1), (1, 0.5)], in: rect)
        }
    }

    private static func document(_ rect: CGRect) -> CGPath {
        let fold = rect.height * 0.15
        let path = CGMutablePath()
        path.move(to: rect.origin)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - fold))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - fold),
            control1: CGPoint(x: rect.minX + rect.width * 0.67, y: rect.maxY - fold * 2.5),
            control2: CGPoint(x: rect.minX + rect.width * 0.33, y: rect.maxY + fold * 0.5)
        )
        path.closeSubpath()
        return path
    }

    private static func cloud(_ rect: CGRect) -> CGPath {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        let path = CGMutablePath()
        path.move(to: p(0.25, 0.25))
        path.addCurve(to: p(0.16, 0.55), control1: p(0.05, 0.25), control2: p(0, 0.5))
        path.addCurve(to: p(0.31, 0.8), control1: p(0, 0.66), control2: p(0.18, 0.9))
        path.addCurve(to: p(0.8, 0.8), control1: p(0.4, 1), control2: p(0.7, 1))
        path.addCurve(to: p(0.875, 0.5), control1: p(1, 0.8), control2: p(1, 0.6))
        path.addCurve(to: p(0.625, 0.2), control1: p(1, 0.3), control2: p(0.8, 0.1))
        path.addCurve(to: p(0.25, 0.25), control1: p(0.5, 0.05), control2: p(0.3, 0.05))
        path.closeSubpath()
        return path
    }

    private static func actor(_ rect: CGRect) -> CGPath {
        let w = rect.width, h = rect.height
        let head = w * 2 / 6
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x, y: rect.minY + y) }
        let path = CGMutablePath()
        path.move(to: p(0, h))
        path.addCurve(to: p(w / 2, 2 * h / 5), control1: p(0, 3 * h / 5), control2: p(0, 2 * h / 5))
        path.addCurve(to: p(w / 2, 0), control1: p(w / 2 - head, 2 * h / 5), control2: p(w / 2 - head, 0))
        path.addCurve(to: p(w / 2, 2 * h / 5), control1: p(w / 2 + head, 0), control2: p(w / 2 + head, 2 * h / 5))
        path.addCurve(to: p(w, h), control1: p(w, 2 * h / 5), control2: p(w, 3 * h / 5))
        path.closeSubpath()
        return path
    }

    private static func cylinder(_ rect: CGRect) -> ShapeGeometry {
        let dy = min(15, rect.height / 4)
        let rx = rect.width / 2
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x, y: rect.minY + y) }
        let k = kappa

        let outline = CGMutablePath()
        outline.move(to: p(0, dy))
        // upper half of the top ellipse, left to right
        outline.addCurve(to: p(rx, 0), control1: p(0, dy - dy * k), control2: p(rx - rx * k, 0))
        outline.addCurve(to: p(rect.width, dy), control1: p(rx + rx * k, 0), control2: p(rect.width, dy - dy * k))
        outline.addLine(to: p(rect.width, rect.height - dy))
        // lower half of the bottom ellipse, right to left
        outline.addCurve(to: p(rx, rect.height), control1: p(rect.width, rect.height - dy + dy * k), control2: p(rx + rx * k, rect.height))
        outline.addCurve(to: p(0, rect.height - dy), control1: p(rx - rx * k, rect.height), control2: p(0, rect.height - dy + dy * k))
        outline.closeSubpath()

        // lower half of the top ellipse: the rim
        let rim = CGMutablePath()
        rim.move(to: p(0, dy))
        rim.addCurve(to: p(rx, 2 * dy), control1: p(0, dy + dy * k), control2: p(rx - rx * k, 2 * dy))
        rim.addCurve(to: p(rect.width, dy), control1: p(rx + rx * k, 2 * dy), control2: p(rect.width, dy + dy * k))
        return ShapeGeometry(fill: outline, lines: [rim])
    }

    private static func swimlane(_ rect: CGRect, _ style: Style) -> ShapeGeometry {
        let start = CGFloat(Double(style["startSize"] ?? "") ?? 23)
        let horizontal = style["horizontal"] != "0"
        let line = CGMutablePath()
        if horizontal {
            let y = rect.minY + min(start, rect.height)
            line.move(to: CGPoint(x: rect.minX, y: y))
            line.addLine(to: CGPoint(x: rect.maxX, y: y))
        } else {
            let x = rect.minX + min(start, rect.width)
            line.move(to: CGPoint(x: x, y: rect.minY))
            line.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        var result = ShapeGeometry(fill: rectangle(rect, style), lines: [line])
        result.headerHeight = start
        result.hasHorizontalHeader = horizontal
        return result
    }

    // MARK: Style helpers

    private static func fraction(_ text: String?, default fallback: CGFloat, max upper: CGFloat) -> CGFloat {
        guard let text, let value = Double(text) else { return fallback }
        return max(0, min(CGFloat(value), upper))
    }

    private static func absoluteSize(_ text: String?, default fallback: CGFloat, in rect: CGRect) -> CGFloat {
        let value = text.flatMap(Double.init).map { CGFloat($0) } ?? fallback
        return max(0, min(value, min(rect.width, rect.height)))
    }
}

private extension CGPath {
    /// Each subpath on its own, so every bar can be stroked and counted separately.
    func splitSubpaths() -> [CGPath] {
        var result: [CGPath] = []
        var current = CGMutablePath()
        applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint:
                if !current.isEmpty { result.append(current) }
                current = CGMutablePath()
                current.move(to: e.points[0])
            case .addLineToPoint:
                current.addLine(to: e.points[0])
            default:
                break
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}
