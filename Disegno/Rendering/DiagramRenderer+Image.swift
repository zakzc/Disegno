import AppKit

extension DiagramRenderer {
    /// The whole diagram on its palette background, in sRGB. `nil` for an empty diagram.
    func bitmap(scale: CGFloat, padding: CGFloat) -> NSBitmapImageRep? {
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

        context.setFillColor(ColorResolver.color(hex: palette.backgroundHex))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Flip so the diagram's y axis points down, then move the content area to the origin.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        draw(in: context)
        return context.makeImage().map { NSBitmapImageRep(cgImage: $0) }
    }
}
