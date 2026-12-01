import AppKit

extension DiagramRenderer {
    /// The whole diagram on its palette background, in sRGB. `nil` for an empty diagram.
    func bitmap(scale: CGFloat, padding: CGFloat, transparent: Bool = false) -> NSBitmapImageRep? {
        let content = contentBounds()
        guard content.width > 0 || content.height > 0, scale > 0 else { return nil }
        let area = content.insetBy(dx: -padding, dy: -padding)
        let width = max(1, Int((area.width * scale).rounded())), height = max(1, Int((area.height * scale).rounded()))
        guard width > 0, height > 0, width * height < 200_000_000,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        if !transparent {
            context.setFillColor(ColorResolver.color(hex: palette.backgroundHex))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        // Flip so the diagram's y axis points down, then move the content area to the origin.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        draw(in: context)
        return context.makeImage().map { NSBitmapImageRep(cgImage: $0) }
    }

    /// The whole diagram as a one-page vector PDF the size of the content plus `padding`. `nil` for an empty diagram.
    func pdf(padding: CGFloat, transparent: Bool = false) -> Data? {
        let content = contentBounds()
        guard content.width > 0 || content.height > 0 else { return nil }
        let area = content.insetBy(dx: -padding, dy: -padding)
        var box = CGRect(origin: .zero, size: area.size)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        context.beginPDFPage(nil)
        if !transparent {
            context.setFillColor(ColorResolver.color(hex: palette.backgroundHex))
            context.fill(box)
        }
        context.translateBy(x: 0, y: box.height)
        context.scaleBy(x: 1, y: -1)
        context.translateBy(x: -area.minX, y: -area.minY)
        draw(in: context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
