import CoreGraphics

/// Turns routed edge points into a path, and finds positions along an edge for labels.
enum EdgePath {
    private static let cornerRadius: CGFloat = 10

    static func path(_ points: [CGPoint], curved: Bool, rounded: Bool) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }

        if curved && points.count > 2 {
            for index in 1..<(points.count - 1) {
                let control = points[index], next = points[index + 1]
                let end = index == points.count - 2 ? next : CGPoint(x: (control.x + next.x) / 2, y: (control.y + next.y) / 2)
                path.addQuadCurve(to: end, control: control)
            }
        } else if rounded && points.count > 2 {
            for index in 1..<(points.count - 1) {
                let previous = points[index - 1], corner = points[index], next = points[index + 1]
                let before = toward(previous, from: corner, distance: min(cornerRadius, distance(previous, corner) / 2))
                let after = toward(next, from: corner, distance: min(cornerRadius, distance(next, corner) / 2))
                path.addLine(to: before)
                path.addQuadCurve(to: after, control: corner)
            }
            path.addLine(to: points[points.count - 1])
        } else {
            for point in points.dropFirst() { path.addLine(to: point) }
        }
        return path
    }

    /// Where an edge label sits: `geometry.x` runs from -1 (source) to 1 (target) along the line,
    /// `geometry.y` is the distance to the side, and `offset` is added last.
    static func labelPoint(_ points: [CGPoint], geometry: Geometry) -> CGPoint {
        guard points.count >= 2 else { return points.first ?? .zero }
        let fraction = geometry.relative ? max(0, min(1, (geometry.x + 1) / 2)) : 0.5
        let (point, direction) = pointAlong(points, fraction: fraction)
        let side = geometry.relative ? geometry.y : 0
        return CGPoint(
            x: point.x - direction.y * side + (geometry.offset?.x ?? 0),
            y: point.y + direction.x * side + (geometry.offset?.y ?? 0)
        )
    }

    /// The point at `fraction` of the total length, and the unit direction of that segment.
    static func pointAlong(_ points: [CGPoint], fraction: CGFloat) -> (CGPoint, CGPoint) {
        var lengths: [CGFloat] = []
        for (a, b) in zip(points, points.dropFirst()) { lengths.append(distance(a, b)) }
        let total = lengths.reduce(0, +)
        guard total > 0 else { return (points[0], CGPoint(x: 1, y: 0)) }
        var remaining = total * fraction
        for (index, length) in lengths.enumerated() {
            if remaining <= length || index == lengths.count - 1 {
                let a = points[index], b = points[index + 1]
                let t = length > 0 ? remaining / length : 0
                let direction = length > 0 ? CGPoint(x: (b.x - a.x) / length, y: (b.y - a.y) / length) : CGPoint(x: 1, y: 0)
                return (CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), direction)
            }
            remaining -= length
        }
        return (points[points.count - 1], CGPoint(x: 1, y: 0))
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
    }

    private static func toward(_ target: CGPoint, from origin: CGPoint, distance length: CGFloat) -> CGPoint {
        let total = distance(origin, target)
        guard total > 0 else { return origin }
        return CGPoint(x: origin.x + (target.x - origin.x) * length / total, y: origin.y + (target.y - origin.y) * length / total)
    }
}
