import CoreGraphics

/// An arrowhead drawn at one end of an edge (port of `mxMarker`).
struct Marker {
    enum Kind: Equatable, Sendable {
        case classic, classicThin, block, blockThin, open, openThin, oval, diamond, diamondThin

        /// `nil` for `none`, an empty value, or a name this app does not draw.
        init?(name: String?) {
            switch name {
            case "classic": self = .classic
            case "classicThin": self = .classicThin
            case "block": self = .block
            case "blockThin": self = .blockThin
            case "open": self = .open
            case "openThin": self = .openThin
            case "oval": self = .oval
            case "diamond": self = .diamond
            case "diamondThin": self = .diamondThin
            default: return nil
            }
        }
    }

    var path: CGPath
    /// Closed shapes are filled (unless the style says `endFill=0`); open arrows are only stroked.
    var isFilled: Bool
    /// Where the edge line must stop so it does not poke through the arrowhead.
    var lineEnd: CGPoint

    /// `from` is the previous point of the line; the marker points from `from` toward `tip`.
    static func make(_ kind: Kind, tip: CGPoint, from: CGPoint, size: CGFloat, strokeWidth sw: CGFloat) -> Marker? {
        let dx = tip.x - from.x, dy = tip.y - from.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 0 else { return nil }
        let ux = dx / length, uy = dy / length
        let extent = size + sw
        let unitX = ux * extent, unitY = uy * extent
        let pt = CGPoint(x: tip.x - ux * sw * 1.118, y: tip.y - uy * sw * 1.118)
        let path = CGMutablePath()

        switch kind {
        case .classic, .classicThin, .block, .blockThin:
            let thin = kind == .classicThin || kind == .blockThin
            let w: CGFloat = thin ? 3 : 2
            let notched = kind == .classic || kind == .classicThin
            path.move(to: pt)
            path.addLine(to: CGPoint(x: pt.x - unitX - unitY / w, y: pt.y - unitY + unitX / w))
            if notched { path.addLine(to: CGPoint(x: pt.x - unitX * 0.75, y: pt.y - unitY * 0.75)) }
            path.addLine(to: CGPoint(x: pt.x + unitY / w - unitX, y: pt.y - unitY - unitX / w))
            path.closeSubpath()
            let f: CGFloat = notched ? 0.75 : 1
            return Marker(path: path, isFilled: true, lineEnd: CGPoint(x: pt.x - unitX * f, y: pt.y - unitY * f))

        case .open, .openThin:
            let w: CGFloat = kind == .openThin ? 3 : 2
            path.move(to: CGPoint(x: pt.x - unitX - unitY / w, y: pt.y - unitY + unitX / w))
            path.addLine(to: pt)
            path.addLine(to: CGPoint(x: pt.x + unitY / w - unitX, y: pt.y - unitY - unitX / w))
            return Marker(path: path, isFilled: false, lineEnd: pt)

        case .oval:
            let radius = extent / 2
            let center = CGPoint(x: pt.x - ux * radius, y: pt.y - uy * radius)
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: extent, height: extent))
            return Marker(path: path, isFilled: true, lineEnd: CGPoint(x: pt.x - unitX, y: pt.y - unitY))

        case .diamond, .diamondThin:
            let half = extent / (kind == .diamondThin ? 3 : 2)
            let middle = CGPoint(x: pt.x - unitX / 2, y: pt.y - unitY / 2)
            let perpX = -uy * half, perpY = ux * half
            path.move(to: pt)
            path.addLine(to: CGPoint(x: middle.x + perpX, y: middle.y + perpY))
            path.addLine(to: CGPoint(x: pt.x - unitX, y: pt.y - unitY))
            path.addLine(to: CGPoint(x: middle.x - perpX, y: middle.y - perpY))
            path.closeSubpath()
            return Marker(path: path, isFilled: true, lineEnd: CGPoint(x: pt.x - unitX, y: pt.y - unitY))
        }
    }
}
