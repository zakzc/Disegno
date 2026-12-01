import Foundation

/// Reads SVG files: draw.io's own SVGs carry the whole diagram in `content`; any other SVG becomes an image cell.
enum SVGImport {
    private static let largestSide: Double = 1000
    private static let fallbackSide: Double = 200

    private static func root(of data: Data) -> XMLElement? {
        guard !data.isEmpty,
              let document = try? XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever]),
              let root = document.rootElement(), root.localName == "svg" else { return nil }
        return root
    }

    /// The `<mxfile>` text a draw.io SVG carries in its `content` attribute, or `nil` for any other SVG.
    static func drawioContent(in data: Data) -> Data? {
        guard let content = root(of: data)?.attribute(forName: "content")?.stringValue,
              content.contains("<mxfile") || content.contains("<mxGraphModel") else { return nil }
        return Data(content.utf8)
    }

    /// A new one-page diagram holding the SVG as a single image cell (the data stays inline, as in draw.io).
    static func imageFile(from data: Data, title: String) -> DiagramFile? {
        guard let svg = root(of: data) else { return nil }
        let size = imageSize(of: svg)
        var file = DiagramFile.blank(pageName: title)
        guard let layer = file.pages[0].model.childOrder[file.pages[0].model.rootID]?.first else { return nil }
        var cell = Cell(id: DiagramFile.randomPageID(), parent: layer, kind: .vertex)
        cell.style = Style(
            "shape=image;verticalLabelPosition=bottom;verticalAlign=top;aspect=fixed;imageAspect=0;image=data:image/svg+xml,\(data.base64EncodedString());"
        )
        cell.geometry = Geometry(x: 0, y: 0, width: size.width, height: size.height)
        guard (try? file.pages[0].model.apply(.add(cell))) != nil else { return nil }
        return file
    }

    private static func imageSize(of svg: XMLElement) -> (width: Double, height: Double) {
        func length(_ name: String) -> Double? {
            guard let text = svg.attribute(forName: name)?.stringValue, !text.contains("%") else { return nil }
            let digits = text.prefix { $0.isNumber || $0 == "." }
            guard let value = Double(digits), value.isFinite, value > 0 else { return nil }
            return value
        }
        var width = length("width"), height = length("height")
        if width == nil || height == nil, let box = svg.attribute(forName: "viewBox")?.stringValue {
            let parts = box.split { $0 == " " || $0 == "," }.compactMap { Double($0) }
            if parts.count == 4, parts[2] > 0, parts[3] > 0 {
                width = width ?? parts[2]
                height = height ?? parts[3]
            }
        }
        var w = width ?? fallbackSide, h = height ?? fallbackSide
        let longest = max(w, h)
        if longest > largestSide {
            w *= largestSide / longest
            h *= largestSide / longest
        }
        return (w, h)
    }
}
