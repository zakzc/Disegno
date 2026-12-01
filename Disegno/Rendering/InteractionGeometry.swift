import CoreGraphics
import Foundation

// MARK: - Snapping

/// A thin line drawn while dragging, to show what the shape lines up with.
struct GuideLine: Equatable, Sendable {
    enum Axis: Sendable { case vertical, horizontal }
    var axis: Axis
    /// The x (vertical line) or y (horizontal line) the shapes line up on.
    var position: CGFloat
    var from: CGFloat
    var to: CGFloat
}

struct SnapResult: Equatable, Sendable {
    var delta: CGSize
    var guides: [GuideLine]
}

enum Snapping {
    static func snapToGrid(_ value: CGFloat, size: CGFloat) -> CGFloat {
        guard size > 0 else { return value }
        return (value / size).rounded() * size
    }

    /// Adjusts a drag so the moving bounds line up with other shapes (edges and centers, within
    /// `tolerance`) or, where nothing lines up, with the grid.
    static func move(
        _ moving: CGRect, by raw: CGSize, others: [CGRect], gridSize: CGFloat?, guides useGuides: Bool, tolerance: CGFloat
    ) -> SnapResult {
        let moved = moving.offsetBy(dx: raw.width, dy: raw.height)
        var dx = raw.width, dy = raw.height
        var xTarget: CGFloat?, yTarget: CGFloat?

        if useGuides {
            if let (diff, target) = nearest([moved.minX, moved.midX, moved.maxX], others.flatMap { [$0.minX, $0.midX, $0.maxX] }, tolerance) {
                dx += diff
                xTarget = target
            }
            if let (diff, target) = nearest([moved.minY, moved.midY, moved.maxY], others.flatMap { [$0.minY, $0.midY, $0.maxY] }, tolerance) {
                dy += diff
                yTarget = target
            }
        }
        if xTarget == nil, let grid = gridSize { dx = snapToGrid(moving.minX + raw.width, size: grid) - moving.minX }
        if yTarget == nil, let grid = gridSize { dy = snapToGrid(moving.minY + raw.height, size: grid) - moving.minY }

        let final = moving.offsetBy(dx: dx, dy: dy)
        var lines: [GuideLine] = []
        if let xTarget {
            let spanned = others.filter { [$0.minX, $0.midX, $0.maxX].contains { abs($0 - xTarget) < 0.0001 } }
            let top = min(final.minY, spanned.map(\.minY).min() ?? final.minY)
            let bottom = max(final.maxY, spanned.map(\.maxY).max() ?? final.maxY)
            lines.append(GuideLine(axis: .vertical, position: xTarget, from: top, to: bottom))
        }
        if let yTarget {
            let spanned = others.filter { [$0.minY, $0.midY, $0.maxY].contains { abs($0 - yTarget) < 0.0001 } }
            let left = min(final.minX, spanned.map(\.minX).min() ?? final.minX)
            let right = max(final.maxX, spanned.map(\.maxX).max() ?? final.maxX)
            lines.append(GuideLine(axis: .horizontal, position: yTarget, from: left, to: right))
        }
        return SnapResult(delta: CGSize(width: dx, height: dy), guides: lines)
    }

    /// The smallest adjustment (and the line it snaps to) that brings one of `lines` onto one of `targets`.
    private static func nearest(_ lines: [CGFloat], _ targets: [CGFloat], _ tolerance: CGFloat) -> (CGFloat, CGFloat)? {
        var best: (CGFloat, CGFloat)?
        for line in lines {
            for target in targets {
                let diff = target - line
                if abs(diff) <= tolerance, best.map({ abs(diff) < abs($0.0) }) ?? true { best = (diff, target) }
            }
        }
        return best
    }
}

// MARK: - Resize

enum ResizeHandle: CaseIterable, Sendable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    private var horizontal: Int {
        switch self {
        case .topLeft, .left, .bottomLeft: -1
        case .topRight, .right, .bottomRight: 1
        case .top, .bottom: 0
        }
    }

    private var vertical: Int {
        switch self {
        case .topLeft, .top, .topRight: -1
        case .bottomLeft, .bottom, .bottomRight: 1
        case .left, .right: 0
        }
    }

    func position(in bounds: CGRect) -> CGPoint {
        CGPoint(
            x: horizontal < 0 ? bounds.minX : (horizontal > 0 ? bounds.maxX : bounds.midX),
            y: vertical < 0 ? bounds.minY : (vertical > 0 ? bounds.maxY : bounds.midY)
        )
    }

    /// Where the rotation handle sits: above the top edge, in the middle.
    static func rotationHandle(for bounds: CGRect, distance: CGFloat) -> CGPoint {
        CGPoint(x: bounds.midX, y: bounds.minY - distance)
    }

    /// The bounds after dragging this handle to `point`.
    /// - `keepAspect` (Shift) keeps the width-to-height ratio, `fromCenter` (Option) resizes around the center.
    func resized(
        _ bounds: CGRect, to point: CGPoint, keepAspect: Bool = false, fromCenter: Bool = false,
        gridSize: CGFloat? = nil, minSize: CGFloat = 1
    ) -> CGRect {
        var target = point
        if let gridSize {
            target.x = Snapping.snapToGrid(target.x, size: gridSize)
            target.y = Snapping.snapToGrid(target.y, size: gridSize)
        }
        var width = bounds.width, height = bounds.height
        if horizontal != 0 {
            width = fromCenter ? 2 * abs(target.x - bounds.midX)
                : (horizontal > 0 ? target.x - bounds.minX : bounds.maxX - target.x)
        }
        if vertical != 0 {
            height = fromCenter ? 2 * abs(target.y - bounds.midY)
                : (vertical > 0 ? target.y - bounds.minY : bounds.maxY - target.y)
        }
        if keepAspect, bounds.width > 0, bounds.height > 0 {
            if horizontal != 0 && vertical != 0 {
                let scale = max(width / bounds.width, height / bounds.height)
                width = bounds.width * scale
                height = bounds.height * scale
            } else if horizontal != 0 {
                height = bounds.height * (width / bounds.width)
            } else {
                width = bounds.width * (height / bounds.height)
            }
        }
        width = max(width, minSize)
        height = max(height, minSize)

        let x: CGFloat = fromCenter || horizontal == 0 ? bounds.midX - width / 2
            : (horizontal > 0 ? bounds.minX : bounds.maxX - width)
        let y: CGFloat = fromCenter || vertical == 0 ? bounds.midY - height / 2
            : (vertical > 0 ? bounds.minY : bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

// MARK: - Rotation

enum Rotation {
    /// The angle in degrees, clockwise from straight up, of the line from `center` to `point`.
    /// `snap` (Shift) rounds to the nearest 15°.
    static func angle(center: CGPoint, to point: CGPoint, snap: Bool = false) -> Double {
        var degrees = atan2(Double(point.x - center.x), -Double(point.y - center.y)) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        degrees = (degrees * 1e9).rounded() / 1e9
        if snap { degrees = (degrees / 15).rounded() * 15 }
        return degrees.truncatingRemainder(dividingBy: 360)
    }
}
