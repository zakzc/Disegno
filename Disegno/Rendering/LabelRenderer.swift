import AppKit

/// Draws the label of a cell (plain or HTML) with draw.io's alignment and position rules.
enum LabelRenderer {
    /// The text of a cell, or `nil` if it has none.
    static func text(of cell: Cell) -> String? {
        switch cell.value {
        case .text(let text): text.isEmpty ? nil : text
        case .object(_, let label, _): label.isEmpty ? nil : label
        }
    }

    /// The font and color a cell's label starts from, before any markup.
    static func baseStyle(for style: Style, palette: CanvasBackground) -> (font: LabelFont, color: NSColor) {
        let fontStyle = Int(style.number("fontStyle", 0))
        let font = LabelFont(
            name: style["fontFamily"] ?? "Helvetica",
            size: max(1, style.number("fontSize", 12)),
            bold: fontStyle & 1 != 0,
            italic: fontStyle & 2 != 0,
            underline: fontStyle & 4 != 0,
            strikethrough: fontStyle & 8 != 0
        )
        var color = ColorResolver.resolve(style["fontColor"], role: .font, palette: palette) ?? CGColor(gray: 0, alpha: 0)
        let textOpacity = style.number("textOpacity", 100)
        if textOpacity < 100 { color = color.copy(alpha: color.alpha * textOpacity / 100) ?? color }
        return (font, NSColor(cgColor: color) ?? .black)
    }

    static func attributedText(for cell: Cell, palette: CanvasBackground) -> NSAttributedString? {
        guard let text = text(of: cell) else { return nil }
        let style = cell.style
        let (font, nsColor) = baseStyle(for: style, palette: palette)

        let result = NSMutableAttributedString(
            attributedString: style.flag("html")
                ? HTMLLabel.attributedString(from: text, base: font, color: nsColor)
                : HTMLLabel.plain(text, base: font, color: nsColor)
        )
        let paragraph = NSMutableParagraphStyle()
        switch style["align"] {
        case "left": paragraph.alignment = .left
        case "right": paragraph.alignment = .right
        default: paragraph.alignment = .center
        }
        paragraph.lineBreakMode = .byWordWrapping
        result.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: result.length))
        return result
    }

    /// Draws a vertex label. `bounds` is the shape (or swimlane header) the label belongs to.
    static func draw(_ cell: Cell, in bounds: CGRect, palette: CanvasBackground, context: CGContext) {
        guard let text = attributedText(for: cell, palette: palette) else { return }
        let style = cell.style
        let spacing = style.number("spacing", 2)
        let area = labelArea(bounds, style: style, spacing: spacing)
        let wraps = style["whiteSpace"] == "wrap"
        draw(text, in: area, style: style, wraps: wraps, palette: palette, context: context)
    }

    /// Draws an edge label centered on `point`.
    static func draw(_ cell: Cell, at point: CGPoint, palette: CanvasBackground, context: CGContext) {
        guard let text = attributedText(for: cell, palette: palette) else { return }
        let area = CGRect(x: point.x - 0.5, y: point.y - 0.5, width: 1, height: 1)
        draw(text, in: area, style: cell.style, wraps: false, palette: palette, context: context, centered: true)
    }

    // MARK: Layout

    private static func labelArea(_ bounds: CGRect, style: Style, spacing: CGFloat) -> CGRect {
        var area = bounds
        switch style["labelPosition"] {
        case "left": area.origin.x = bounds.minX - bounds.width
        case "right": area.origin.x = bounds.maxX
        default: break
        }
        switch style["verticalLabelPosition"] {
        case "top": area.origin.y = bounds.minY - bounds.height
        case "bottom": area.origin.y = bounds.maxY
        default: break
        }
        let left = spacing + style.number("spacingLeft", 0), right = spacing + style.number("spacingRight", 0)
        let top = spacing + style.number("spacingTop", 0), bottom = spacing + style.number("spacingBottom", 0)
        area.origin.x += left
        area.origin.y += top
        area.size.width = max(0, area.width - left - right)
        area.size.height = max(0, area.height - top - bottom)
        return area
    }

    private static func draw(
        _ text: NSAttributedString, in area: CGRect, style: Style, wraps: Bool,
        palette: CanvasBackground, context: CGContext, centered: Bool = false
    ) {
        let limit = wraps ? max(area.width, 1) : CGFloat.greatestFiniteMagnitude
        let measured = text.boundingRect(
            with: CGSize(width: limit, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let width = ceil(measured.width) + 1, height = ceil(measured.height)

        let x: CGFloat
        switch centered ? "center" : (style["align"] ?? "center") {
        case "left": x = area.minX
        case "right": x = area.maxX - width
        default: x = area.midX - width / 2
        }
        let y: CGFloat
        switch centered ? "middle" : (style["verticalAlign"] ?? "middle") {
        case "top": y = area.minY
        case "bottom": y = area.maxY - height
        default: y = area.midY - height / 2
        }
        let rect = CGRect(x: x, y: y, width: wraps ? max(width, area.width) : width, height: height)
        let drawRect = wraps ? CGRect(x: area.minX, y: y, width: area.width, height: height) : rect

        if let background = style["labelBackgroundColor"],
           let color = ColorResolver.resolve(background, role: .fill, palette: palette) {
            context.setFillColor(color)
            context.fill(drawRect.insetBy(dx: -2, dy: -1))
        }
        if let border = style["labelBorderColor"],
           let color = ColorResolver.resolve(border, role: .stroke, palette: palette) {
            context.setStrokeColor(color)
            context.setLineWidth(1)
            context.stroke(drawRect.insetBy(dx: -2, dy: -1))
        }
        text.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }
}
