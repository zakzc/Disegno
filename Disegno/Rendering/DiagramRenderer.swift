import AppKit

/// Draws one diagram page with Core Graphics. The context uses diagram coordinates with y pointing down
/// (an `NSView` with `isFlipped == true`, or a bitmap flipped by `bitmap(scale:padding:)`).
struct DiagramRenderer {
    let page: DiagramPage
    let palette: CanvasBackground
    let library: StencilLibrary
    private let routes: [String: RoutedEdge]

    /// What drawing and hit testing need to know about each visible cell, in drawing order (back to front),
    /// worked out once so a frame or a pointer move does not walk the model again.
    struct Entry {
        let id: String
        let isEdge: Bool
        /// Shape bounds, or the box around an edge's route.
        let box: CGRect
        let isLocked: Bool
        /// A rotated shape reaches outside its bounds, so it cannot be skipped by its box.
        let isRotated: Bool
    }
    private(set) var entries: [Entry] = []

    init(page: DiagramPage, palette: CanvasBackground, library: StencilLibrary = .shared) {
        self.page = page
        self.palette = palette
        self.library = library
        var routes: [String: RoutedEdge] = [:]
        for (id, cell) in page.model.cells where cell.kind == .edge {
            if let route = EdgeRouter.route(cell, in: page.model) { routes[id] = route }
        }
        self.routes = routes
        self.entries = buildEntries()
    }

    private func buildEntries() -> [Entry] {
        var result: [Entry] = []
        result.reserveCapacity(model.cells.count)
        for id in model.drawOrder() where model.isVisible(id) {
            guard let cell = model.cells[id] else { continue }
            if cell.kind == .edge {
                guard let route = routes[id], let first = route.points.first else { continue }
                let box = route.points.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
                result.append(Entry(id: id, isEdge: true, box: box, isLocked: model.isLocked(id), isRotated: false))
            } else if cell.kind == .vertex || cell.kind == .other, let box = bounds(of: id) {
                result.append(Entry(id: id, isEdge: false, box: box, isLocked: model.isLocked(id), isRotated: cell.style.number("rotation", 0) != 0))
            }
        }
        return result
    }

    var model: GraphModel { page.model }

    func route(of id: String) -> RoutedEdge? { routes[id] }

    // MARK: Bounds

    /// The area covered by all visible shapes and edges; `.zero` for an empty diagram.
    func contentBounds() -> CGRect {
        var result = CGRect.null
        for entry in entries { result = result.union(entry.box) }
        return result.isNull ? .zero : result
    }

    /// Bounds of a vertex, including labels that hang on an edge.
    func bounds(of id: String) -> CGRect? {
        guard let cell = model.cells[id] else { return nil }
        guard let parentID = cell.parent, let parent = model.cells[parentID], parent.kind == .edge else {
            return model.absoluteBounds(of: id)
        }
        guard let route = routes[parentID], let geometry = cell.geometry else { return nil }
        let center = EdgePath.labelPoint(route.points, geometry: geometry)
        return CGRect(
            x: center.x - geometry.width / 2, y: center.y - geometry.height / 2,
            width: geometry.width, height: geometry.height
        )
    }

    // MARK: Drawing

    func draw(in context: CGContext, visibleRect: CGRect? = nil) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        defer { NSGraphicsContext.restoreGraphicsState() }

        for entry in entries {
            if let visibleRect, !entry.box.insetBy(dx: -60, dy: -60).intersects(visibleRect) { continue }
            guard let cell = model.cells[entry.id] else { continue }
            if entry.isEdge {
                drawEdge(cell, in: context, visibleRect: visibleRect)
            } else {
                drawVertex(cell, bounds: entry.box, in: context)
            }
        }
    }

    /// Labels whose text would be smaller than this many screen points are not drawn.
    static let smallestLabelOnScreen: CGFloat = 3

    // MARK: Vertices

    private static let noFillShapes: Set<String> = ["text", "group", "line", "image"]
    private static let noStrokeShapes: Set<String> = ["text", "group", "image"]

    private func drawVertex(_ cell: Cell, bounds: CGRect, in context: CGContext) {
        let style = cell.style
        let shapeName = style["shape"] ?? style.baseName ?? "rectangle"
        let geometry = ShapeRegistry.geometry(for: style, in: bounds, library: library)
        let strokeWidth = max(0, style.number("strokeWidth", 1))

        let fill = Self.noFillShapes.contains(shapeName) && style["fillColor"] == nil
            ? nil : ColorResolver.resolve(style["fillColor"], role: .fill, palette: palette)
        let stroke = Self.noStrokeShapes.contains(shapeName) && style["strokeColor"] == nil
            ? nil : ColorResolver.resolve(style["strokeColor"], role: .stroke, palette: palette)

        let opacity = max(0, min(100, style.number("opacity", 100))) / 100
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let rotation = style.number("rotation", 0) * .pi / 180

        context.saveGState()
        if opacity < 1 {
            context.setAlpha(opacity)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }

        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: rotation)
        context.scaleBy(x: style.flag("flipH") ? -1 : 1, y: style.flag("flipV") ? -1 : 1)
        context.translateBy(x: -center.x, y: -center.y)

        paintShape(cell, geometry: geometry, bounds: bounds, fill: fill, stroke: stroke, strokeWidth: strokeWidth, in: context)
        if !geometry.isKnown { drawUnknownMarker(bounds, color: stroke, in: context) }
        context.restoreGState()

        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: rotation)
        context.translateBy(x: -center.x, y: -center.y)
        drawLabel(cell, geometry: geometry, bounds: bounds, in: context)
        context.restoreGState()

        if opacity < 1 { context.endTransparencyLayer() }
        context.restoreGState()
    }

    private func paintShape(
        _ cell: Cell, geometry: ShapeGeometry, bounds: CGRect, fill: CGColor?, stroke: CGColor?,
        strokeWidth: CGFloat, in context: CGContext
    ) {
        let style = cell.style
        let fillAlpha = style.number("fillOpacity", 100) / 100
        let strokeAlpha = style.number("strokeOpacity", 100) / 100

        if style.flag("shadow"), let shadowColor = fill ?? stroke {
            context.saveGState()
            context.translateBy(x: 2, y: 3)
            context.setFillColor(CGColor(gray: 0, alpha: 0.25))
            context.addPath(geometry.fill)
            context.fillPath()
            _ = shadowColor
            context.restoreGState()
        }

        if let image = Self.image(from: style["image"]), geometry.isKnown, (style["shape"] ?? style.baseName) == "image" {
            image.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        if let primitives = geometry.stencilPrimitives {
            paintStencil(primitives, style: style, fill: fill, stroke: stroke, strokeWidth: strokeWidth, in: context)
            return
        }

        if let headerHeight = geometry.headerHeight {
            paintSwimlane(style, geometry: geometry, bounds: bounds, header: headerHeight, fill: fill, in: context, fillAlpha: fillAlpha)
        } else if let fill {
            context.saveGState()
            let color = fill.copy(alpha: fill.alpha * fillAlpha) ?? fill
            if let gradient = style["gradientColor"].flatMap({ ColorResolver.resolve($0, role: .fill, palette: palette) }) {
                context.addPath(geometry.fill)
                context.clip()
                drawGradient(from: color, to: gradient, direction: style["gradientDirection"] ?? "south", in: bounds, context: context)
            } else {
                context.setFillColor(color)
                context.addPath(geometry.fill)
                context.fillPath()
            }
            context.restoreGState()
        }

        guard let stroke, strokeWidth > 0 else { return }
        context.saveGState()
        context.setStrokeColor(stroke.copy(alpha: stroke.alpha * strokeAlpha) ?? stroke)
        context.setLineWidth(strokeWidth)
        applyDash(style, strokeWidth: strokeWidth, in: context)
        if geometry.strokesOutline {
            context.addPath(geometry.fill)
            context.strokePath()
        }
        for line in geometry.lines {
            context.addPath(line)
            context.strokePath()
        }
        context.restoreGState()
    }

    private func paintStencil(
        _ primitives: [StencilPrimitive], style: Style, fill: CGColor?, stroke: CGColor?,
        strokeWidth: CGFloat, in context: CGContext
    ) {
        for primitive in primitives {
            context.saveGState()
            context.setAlpha(primitive.alpha)
            let fillColor = primitive.fillColor.map { ColorResolver.resolve($0, role: .fill, palette: palette) } ?? fill
            let strokeColor = primitive.strokeColor.map { ColorResolver.resolve($0, role: .stroke, palette: palette) } ?? stroke
            if primitive.fill, let fillColor {
                context.setFillColor(fillColor)
                context.addPath(primitive.path)
                context.fillPath()
            }
            if primitive.stroke, let strokeColor, strokeWidth > 0 {
                context.setStrokeColor(strokeColor)
                context.setLineWidth(primitive.strokeWidth ?? strokeWidth)
                if primitive.dashed || style.flag("dashed") { applyDash(style, strokeWidth: strokeWidth, in: context) }
                context.addPath(primitive.path)
                context.strokePath()
            }
            context.restoreGState()
        }
    }

    private func paintSwimlane(
        _ style: Style, geometry: ShapeGeometry, bounds: CGRect, header: CGFloat,
        fill: CGColor?, in context: CGContext, fillAlpha: CGFloat
    ) {
        let size = geometry.hasHorizontalHeader ? min(header, bounds.height) : min(header, bounds.width)
        let headerRect = geometry.hasHorizontalHeader
            ? CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: size)
            : CGRect(x: bounds.minX, y: bounds.minY, width: size, height: bounds.height)
        if let body = style["swimlaneFillColor"].flatMap({ ColorResolver.resolve($0, role: .fill, palette: palette) }) {
            context.setFillColor(body)
            context.fill(bounds)
        }
        if let fill {
            context.setFillColor(fill.copy(alpha: fill.alpha * fillAlpha) ?? fill)
            context.fill(headerRect)
        }
    }

    private func drawGradient(from: CGColor, to: CGColor, direction: String, in rect: CGRect, context: CGContext) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [from, to] as CFArray, locations: nil) else { return }
        let start: CGPoint, end: CGPoint
        switch direction {
        case "north": (start, end) = (CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.midX, y: rect.minY))
        case "east": (start, end) = (CGPoint(x: rect.minX, y: rect.midY), CGPoint(x: rect.maxX, y: rect.midY))
        case "west": (start, end) = (CGPoint(x: rect.maxX, y: rect.midY), CGPoint(x: rect.minX, y: rect.midY))
        default: (start, end) = (CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY))
        }
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private func applyDash(_ style: Style, strokeWidth: CGFloat, in context: CGContext) {
        guard style.flag("dashed") else { return }
        let numbers = (style["dashPattern"] ?? "3 3").split(whereSeparator: { $0 == " " || $0 == "," })
            .compactMap { Double($0) }.map { CGFloat($0) }.filter { $0 > 0 }
        guard !numbers.isEmpty else { return }
        let scale = style.flag("fixDash") ? 1 : max(strokeWidth, 1)
        context.setLineDash(phase: 0, lengths: numbers.map { $0 * scale })
    }

    private func drawUnknownMarker(_ bounds: CGRect, color: CGColor?, in context: CGContext) {
        let size = min(10, min(bounds.width, bounds.height) / 2)
        guard size > 2 else { return }
        context.saveGState()
        context.setFillColor(color ?? ColorResolver.color(hex: palette.arrowHex))
        context.move(to: CGPoint(x: bounds.maxX - size, y: bounds.minY))
        context.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY))
        context.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY + size))
        context.closePath()
        context.fillPath()
        context.restoreGState()
    }

    private func drawLabel(_ cell: Cell, geometry: ShapeGeometry, bounds: CGRect, in context: CGContext) {
        guard LabelRenderer.text(of: cell) != nil else { return }
        // Text smaller than a few pixels on screen is a smudge: skip laying it out when zoomed far out.
        let ctm = context.ctm
        guard cell.style.number("fontSize", 12) * hypot(ctm.a, ctm.b) >= Self.smallestLabelOnScreen else { return }
        guard let header = geometry.headerHeight else {
            if cell.style["horizontal"] == "0" {
                // `horizontal=0` turns the label a quarter turn, whatever the shape.
                context.saveGState()
                context.translateBy(x: bounds.midX, y: bounds.midY)
                context.rotate(by: -.pi / 2)
                let area = CGRect(x: -bounds.height / 2, y: -bounds.width / 2, width: bounds.height, height: bounds.width)
                LabelRenderer.draw(cell, in: area, palette: palette, context: context)
                context.restoreGState()
            } else {
                LabelRenderer.draw(cell, in: bounds, palette: palette, context: context)
            }
            return
        }
        if geometry.hasHorizontalHeader {
            let area = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: min(header, bounds.height))
            LabelRenderer.draw(cell, in: area, palette: palette, context: context)
        } else {
            let strip = CGRect(x: bounds.minX, y: bounds.minY, width: min(header, bounds.width), height: bounds.height)
            context.saveGState()
            context.translateBy(x: strip.midX, y: strip.midY)
            context.rotate(by: -.pi / 2)
            let area = CGRect(x: -strip.height / 2, y: -strip.width / 2, width: strip.height, height: strip.width)
            LabelRenderer.draw(cell, in: area, palette: palette, context: context)
            context.restoreGState()
        }
    }

    /// Images embedded as `data:image/…;base64,…` or draw.io's `data:image/…,…`. Web addresses are not fetched.
    private static func image(from value: String?) -> NSImage? {
        guard let value, value.hasPrefix("data:"), let comma = value.firstIndex(of: ",") else { return nil }
        let payload = String(value[value.index(after: comma)...])
        guard let data = Data(base64Encoded: payload, options: .ignoreUnknownCharacters) else { return nil }
        return NSImage(data: data)
    }

    // MARK: Edges

    private func drawEdge(_ cell: Cell, in context: CGContext, visibleRect: CGRect?) {
        guard let route = routes[cell.id], route.points.count >= 2 else { return }
        let style = cell.style
        let box = route.points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        if let visibleRect, !box.insetBy(dx: -60, dy: -60).intersects(visibleRect) { return }

        let strokeWidth = max(0, style.number("strokeWidth", 1))
        guard let stroke = ColorResolver.resolve(style["strokeColor"], role: .stroke, palette: palette) else { return }
        let opacity = max(0, min(100, style.number("opacity", 100))) / 100

        context.saveGState()
        if opacity < 1 {
            context.setAlpha(opacity)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }

        var points = route.points
        let endKind = Marker.Kind(name: style["endArrow"] ?? "classic")
        let startKind = Marker.Kind(name: style["startArrow"])
        let endMarker = endKind.flatMap { marker($0, tip: points[points.count - 1], neighbors: points.reversed(), size: style.number("endSize", 6), width: strokeWidth) }
        let startMarker = startKind.flatMap { marker($0, tip: points[0], neighbors: points, size: style.number("startSize", 6), width: strokeWidth) }
        if let endMarker { points[points.count - 1] = endMarker.lineEnd }
        if let startMarker { points[0] = startMarker.lineEnd }

        context.setStrokeColor(stroke)
        context.setLineWidth(strokeWidth)
        context.setLineJoin(.round)
        applyDash(style, strokeWidth: strokeWidth, in: context)
        if strokeWidth > 0 {
            context.addPath(EdgePath.path(points, curved: route.isCurved, rounded: style.flag("rounded")))
            context.strokePath()
        }
        context.setLineDash(phase: 0, lengths: [])

        for (marker, fillFlag) in [(startMarker, style["startFill"]), (endMarker, style["endFill"])] {
            guard let marker else { continue }
            context.addPath(marker.path)
            if marker.isFilled, fillFlag != "0" {
                context.setFillColor(stroke)
                context.drawPath(using: .fillStroke)
            } else {
                context.strokePath()
            }
        }

        if LabelRenderer.text(of: cell) != nil, let geometry = cell.geometry {
            let center = EdgePath.labelPoint(route.points, geometry: geometry)
            LabelRenderer.draw(cell, at: center, palette: palette, context: context)
        }
        if opacity < 1 { context.endTransparencyLayer() }
        context.restoreGState()
    }

    private func marker(_ kind: Marker.Kind, tip: CGPoint, neighbors: [CGPoint], size: CGFloat, width: CGFloat) -> Marker? {
        guard let from = neighbors.dropFirst().first(where: { $0 != tip }) else { return nil }
        return Marker.make(kind, tip: tip, from: from, size: size, strokeWidth: width)
    }
}
