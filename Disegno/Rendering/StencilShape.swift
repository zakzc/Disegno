import CoreGraphics
import Foundation

/// One painted piece of a stencil, in the coordinates of the shape's bounds.
struct StencilPrimitive {
    var path: CGPath
    var fill: Bool
    var stroke: Bool
    /// Colors set by the stencil itself (`fillcolor`, `strokecolor`); `nil` uses the shape's style.
    var fillColor: String?
    var strokeColor: String?
    /// `nil` uses the shape's stroke width.
    var strokeWidth: CGFloat?
    var alpha: CGFloat = 1
    var dashed = false
}

/// A shape from draw.io's stencil XML (port of `mxStencil`).
struct Stencil {
    enum Operation {
        case path([PathStep])
        case rect(CGRect)
        case roundRect(CGRect, arcSize: CGFloat)
        case ellipse(CGRect)
        case fill, stroke, fillStroke
        case fillColor(String), strokeColor(String), strokeWidth(CGFloat?)
        case alpha(CGFloat), dashed(Bool)
        case save, restore
    }

    enum PathStep {
        case move(CGPoint), line(CGPoint), quad(CGPoint, CGPoint), curve(CGPoint, CGPoint, CGPoint)
        case arc(rx: CGFloat, ry: CGFloat, rotation: CGFloat, large: Bool, sweep: Bool, to: CGPoint)
        case close
    }

    var name: String
    var width: CGFloat
    var height: CGFloat
    var isAspectFixed: Bool
    var operations: [Operation]

    func primitives(in bounds: CGRect) -> [StencilPrimitive] {
        let transform = placement(in: bounds)
        let scale = min(transform.a, transform.d)
        var result: [StencilPrimitive] = []
        var current = CGMutablePath()
        var state = State()
        var stack: [State] = []

        func paint(fill: Bool, stroke: Bool) {
            guard !current.isEmpty else { return }
            result.append(StencilPrimitive(
                path: current.copy() ?? current, fill: fill, stroke: stroke,
                fillColor: state.fillColor, strokeColor: state.strokeColor,
                strokeWidth: state.strokeWidth.map { $0 * scale }, alpha: state.alpha, dashed: state.dashed
            ))
        }

        for operation in operations {
            switch operation {
            case .path(let steps):
                current = CGMutablePath()
                Self.build(steps, into: current, transform: transform)
            case .rect(let rect):
                current = CGMutablePath()
                current.addRect(rect, transform: transform)
            case .roundRect(let rect, let arcSize):
                current = CGMutablePath()
                let radius = min(rect.width, rect.height) * arcSize / 200
                current.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil), transform: transform)
            case .ellipse(let rect):
                current = CGMutablePath()
                current.addEllipse(in: rect, transform: transform)
            case .fill: paint(fill: true, stroke: false)
            case .stroke: paint(fill: false, stroke: true)
            case .fillStroke: paint(fill: true, stroke: true)
            case .fillColor(let value): state.fillColor = value
            case .strokeColor(let value): state.strokeColor = value
            case .strokeWidth(let value): state.strokeWidth = value
            case .alpha(let value): state.alpha = value
            case .dashed(let value): state.dashed = value
            case .save: stack.append(state)
            case .restore: if let saved = stack.popLast() { state = saved }
            }
        }
        return result
    }

    /// All shapes the stencil builds, as one path (for hit testing and shadows).
    func outline(in bounds: CGRect) -> CGPath {
        let transform = placement(in: bounds)
        let combined = CGMutablePath()
        for operation in operations {
            switch operation {
            case .path(let steps): Self.build(steps, into: combined, transform: transform)
            case .rect(let rect): combined.addRect(rect, transform: transform)
            case .roundRect(let rect, _): combined.addRect(rect, transform: transform)
            case .ellipse(let rect): combined.addEllipse(in: rect, transform: transform)
            default: break
            }
        }
        return combined
    }

    // MARK: Private

    private struct State {
        var fillColor: String?
        var strokeColor: String?
        var strokeWidth: CGFloat?
        var alpha: CGFloat = 1
        var dashed = false
    }

    private func placement(in bounds: CGRect) -> CGAffineTransform {
        guard width > 0, height > 0 else { return .identity }
        var sx = bounds.width / width, sy = bounds.height / height
        var origin = bounds.origin
        if isAspectFixed {
            let s = min(sx, sy)
            origin.x += (bounds.width - width * s) / 2
            origin.y += (bounds.height - height * s) / 2
            sx = s
            sy = s
        }
        return CGAffineTransform(a: sx, b: 0, c: 0, d: sy, tx: origin.x, ty: origin.y)
    }

    private static func build(_ steps: [PathStep], into path: CGMutablePath, transform: CGAffineTransform) {
        let mapped = CGMutablePath()
        for step in steps {
            switch step {
            case .move(let p): mapped.move(to: p)
            case .line(let p): mapped.addLine(to: p)
            case .quad(let c, let p): mapped.addQuadCurve(to: p, control: c)
            case .curve(let c1, let c2, let p): mapped.addCurve(to: p, control1: c1, control2: c2)
            case .arc(let rx, let ry, let rotation, let large, let sweep, let to):
                arc(mapped, from: mapped.currentPoint, rx: rx, ry: ry, rotation: rotation, large: large, sweep: sweep, to: to)
            case .close: mapped.closeSubpath()
            }
        }
        path.addPath(mapped, transform: transform)
    }

    /// SVG elliptical arc (W3C implementation notes F.6.5) as cubic Béziers.
    private static func arc(
        _ path: CGMutablePath, from p0: CGPoint, rx rawRx: CGFloat, ry rawRy: CGFloat,
        rotation: CGFloat, large: Bool, sweep: Bool, to p1: CGPoint
    ) {
        var rx = abs(rawRx), ry = abs(rawRy)
        guard rx > 0, ry > 0, p0 != p1 else { path.addLine(to: p1); return }
        let phi = rotation * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy, y1 = -sinPhi * dx + cosPhi * dy
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { rx *= lambda.squareRoot(); ry *= lambda.squareRoot() }

        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let coefficient = (large == sweep ? -1 : 1) * max(0, numerator / denominator).squareRoot()
        let cxp = coefficient * rx * y1 / ry, cyp = -coefficient * ry * x1 / rx
        let cx = cosPhi * cxp - sinPhi * cyp + (p0.x + p1.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (p0.y + p1.y) / 2

        let start = atan2((y1 - cyp) / ry, (x1 - cxp) / rx)
        let end = atan2((-y1 - cyp) / ry, (-x1 - cxp) / rx)
        var sweepAngle = end - start
        if !sweep && sweepAngle > 0 { sweepAngle -= 2 * .pi }
        if sweep && sweepAngle < 0 { sweepAngle += 2 * .pi }

        let segments = max(1, Int((abs(sweepAngle) / (.pi / 2)).rounded(.up)))
        let delta = sweepAngle / CGFloat(segments)
        let k = 4 / 3 * tan(delta / 4)
        func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            CGPoint(x: cx + rx * cosPhi * u - ry * sinPhi * v, y: cy + rx * sinPhi * u + ry * cosPhi * v)
        }
        for index in 0..<segments {
            let a1 = start + CGFloat(index) * delta, a2 = a1 + delta
            let c1 = point(cos(a1) - k * sin(a1), sin(a1) + k * cos(a1))
            let c2 = point(cos(a2) + k * sin(a2), sin(a2) - k * cos(a2))
            let last = index == segments - 1
            path.addCurve(to: last ? p1 : point(cos(a2), sin(a2)), control1: c1, control2: c2)
        }
    }
}

/// A set of stencils, looked up by the `shape=mxgraph.<library>.<name>` style value.
struct StencilLibrary: Sendable {
    fileprivate(set) var stencils: [String: Stencil]

    init(stencils: [String: Stencil] = [:]) { self.stencils = stencils }

    /// Parses one `<shapes name="mxgraph.x">` file; `nil` if it is not a stencil library.
    init?(xml: Data) {
        guard let document = try? XMLDocument(data: xml, options: [.nodeLoadExternalEntitiesNever]),
              let root = document.rootElement(), root.name == "shapes",
              let library = root.attribute(forName: "name")?.stringValue else { return nil }
        var result: [String: Stencil] = [:]
        for shape in root.elements(forName: "shape") {
            guard let stencil = Self.parse(shape) else { continue }
            result[Self.key(library, stencil.name)] = stencil
        }
        self.stencils = result
    }

    func stencil(named name: String) -> Stencil? { stencils[Self.normalize(name)] }

    /// Every stencil file in a bundle (root element `<shapes>`).
    static func bundled(_ bundle: Bundle = .main) -> StencilLibrary {
        var all = StencilLibrary()
        for url in bundle.urls(forResourcesWithExtension: "xml", subdirectory: nil) ?? [] {
            guard let data = try? Data(contentsOf: url), let library = StencilLibrary(xml: data) else { continue }
            all.stencils.merge(library.stencils) { current, _ in current }
        }
        return all
    }

    static let shared = StencilLibrary.bundled()

    // MARK: Parsing

    private static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: " ", with: "_")
    }

    private static func key(_ library: String, _ shape: String) -> String {
        normalize(library) + "." + normalize(shape)
    }

    private static func parse(_ shape: XMLElement) -> Stencil? {
        guard let name = shape.attribute(forName: "name")?.stringValue,
              let width = number(shape, "w"), let height = number(shape, "h") else { return nil }
        var operations: [Stencil.Operation] = []
        for section in ["background", "foreground"] {
            for child in shape.elements(forName: section).first?.children ?? [] {
                if let element = child as? XMLElement, let operation = parseOperation(element) {
                    operations.append(operation)
                }
            }
        }
        return Stencil(
            name: name, width: width, height: height,
            isAspectFixed: shape.attribute(forName: "aspect")?.stringValue == "fixed", operations: operations
        )
    }

    private static func number(_ element: XMLElement, _ name: String) -> CGFloat? {
        guard let text = element.attribute(forName: name)?.stringValue, let value = Double(text), value.isFinite else { return nil }
        return CGFloat(value)
    }

    private static func point(_ e: XMLElement, _ x: String = "x", _ y: String = "y") -> CGPoint {
        CGPoint(x: number(e, x) ?? 0, y: number(e, y) ?? 0)
    }

    private static func parseOperation(_ e: XMLElement) -> Stencil.Operation? {
        switch e.name {
        case "path":
            var steps: [Stencil.PathStep] = []
            for case let step as XMLElement in e.children ?? [] {
                switch step.name {
                case "move": steps.append(.move(point(step)))
                case "line": steps.append(.line(point(step)))
                case "quad": steps.append(.quad(point(step, "x1", "y1"), point(step, "x2", "y2")))
                case "curve": steps.append(.curve(point(step, "x1", "y1"), point(step, "x2", "y2"), point(step, "x3", "y3")))
                case "arc":
                    steps.append(.arc(
                        rx: number(step, "rx") ?? 0, ry: number(step, "ry") ?? 0,
                        rotation: number(step, "x-axis-rotation") ?? 0,
                        large: step.attribute(forName: "large-arc-flag")?.stringValue == "1",
                        sweep: step.attribute(forName: "sweep-flag")?.stringValue == "1",
                        to: point(step)
                    ))
                case "close": steps.append(.close)
                default: break
                }
            }
            return .path(steps)
        case "rect": return .rect(CGRect(x: number(e, "x") ?? 0, y: number(e, "y") ?? 0, width: number(e, "w") ?? 0, height: number(e, "h") ?? 0))
        case "roundrect":
            return .roundRect(
                CGRect(x: number(e, "x") ?? 0, y: number(e, "y") ?? 0, width: number(e, "w") ?? 0, height: number(e, "h") ?? 0),
                arcSize: number(e, "arcsize") ?? 10
            )
        case "ellipse": return .ellipse(CGRect(x: number(e, "x") ?? 0, y: number(e, "y") ?? 0, width: number(e, "w") ?? 0, height: number(e, "h") ?? 0))
        case "fill": return .fill
        case "stroke": return .stroke
        case "fillstroke": return .fillStroke
        case "fillcolor": return e.attribute(forName: "color")?.stringValue.map { .fillColor($0) }
        case "strokecolor": return e.attribute(forName: "color")?.stringValue.map { .strokeColor($0) }
        case "strokewidth":
            let text = e.attribute(forName: "width")?.stringValue
            return .strokeWidth(text.flatMap(Double.init).map { CGFloat($0) })
        case "alpha": return .alpha(number(e, "alpha") ?? 1)
        case "dashed": return .dashed(e.attribute(forName: "dashed")?.stringValue == "1")
        case "save": return .save
        case "restore": return .restore
        default: return nil
        }
    }
}
