import CoreGraphics

/// Where a line from a shape's center toward a point leaves the shape (port of `mxPerimeter`).
enum Perimeter {
    enum Direction: String, Equatable, Sendable {
        case east, west, north, south
    }

    enum Kind: Equatable, Sendable {
        case rectangle, ellipse, rhombus, hexagon
        case triangle(Direction)

        init(style: Style) {
            let direction = Direction(rawValue: style["direction"] ?? "east") ?? .east
            if let named = style["perimeter"] {
                switch named {
                case "ellipsePerimeter": self = .ellipse
                case "rhombusPerimeter": self = .rhombus
                case "trianglePerimeter": self = .triangle(direction)
                case "hexagonPerimeter", "hexagonPerimeter2": self = .hexagon
                default: self = .rectangle
                }
                return
            }
            switch style["shape"] ?? style.baseName {
            case "ellipse", "doubleEllipse": self = .ellipse
            case "rhombus": self = .rhombus
            case "triangle": self = .triangle(direction)
            case "hexagon": self = .hexagon
            default: self = .rectangle
            }
        }
    }

    static func point(_ kind: Kind, in bounds: CGRect, toward target: CGPoint) -> CGPoint {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let dx = target.x - center.x, dy = target.y - center.y
        guard dx != 0 || dy != 0 else { return CGPoint(x: center.x, y: bounds.minY) }

        if kind == .ellipse {
            let rx = bounds.width / 2, ry = bounds.height / 2
            guard rx > 0, ry > 0 else { return center }
            let t = 1 / (((dx / rx) * (dx / rx)) + ((dy / ry) * (dy / ry))).squareRoot()
            return CGPoint(x: center.x + dx * t, y: center.y + dy * t)
        }
        return hit(polygon(kind, bounds), from: center, direction: CGPoint(x: dx, y: dy)) ?? center
    }

    private static func polygon(_ kind: Kind, _ b: CGRect) -> [CGPoint] {
        switch kind {
        case .rectangle, .ellipse:
            return [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY),
                    CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)]
        case .rhombus:
            return [CGPoint(x: b.midX, y: b.minY), CGPoint(x: b.maxX, y: b.midY),
                    CGPoint(x: b.midX, y: b.maxY), CGPoint(x: b.minX, y: b.midY)]
        case .hexagon:
            let inset = b.width * 0.25
            return [CGPoint(x: b.minX + inset, y: b.minY), CGPoint(x: b.maxX - inset, y: b.minY),
                    CGPoint(x: b.maxX, y: b.midY), CGPoint(x: b.maxX - inset, y: b.maxY),
                    CGPoint(x: b.minX + inset, y: b.maxY), CGPoint(x: b.minX, y: b.midY)]
        case .triangle(let direction):
            switch direction {
            case .east: return [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.minX, y: b.maxY), CGPoint(x: b.maxX, y: b.midY)]
            case .west: return [CGPoint(x: b.maxX, y: b.minY), CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.midY)]
            case .north: return [CGPoint(x: b.midX, y: b.minY), CGPoint(x: b.minX, y: b.maxY), CGPoint(x: b.maxX, y: b.maxY)]
            case .south: return [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY), CGPoint(x: b.midX, y: b.maxY)]
            }
        }
    }

    /// The first point where the ray `origin + t * direction` (t > 0) crosses the polygon outline.
    private static func hit(_ polygon: [CGPoint], from origin: CGPoint, direction: CGPoint) -> CGPoint? {
        var best: CGFloat?
        for index in polygon.indices {
            let a = polygon[index], b = polygon[(index + 1) % polygon.count]
            let ex = b.x - a.x, ey = b.y - a.y
            let denominator = direction.x * ey - direction.y * ex
            guard abs(denominator) > 1e-12 else { continue }
            let t = ((a.x - origin.x) * ey - (a.y - origin.y) * ex) / denominator
            let s = ((a.x - origin.x) * direction.y - (a.y - origin.y) * direction.x) / denominator
            if t > 1e-9, s >= -1e-9, s <= 1 + 1e-9, best.map({ t < $0 }) ?? true { best = t }
        }
        return best.map { CGPoint(x: origin.x + direction.x * $0, y: origin.y + direction.y * $0) }
    }
}
