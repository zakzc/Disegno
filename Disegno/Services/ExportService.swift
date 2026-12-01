import AppKit
import Foundation

enum ExportError: LocalizedError {
    case empty, failed

    var errorDescription: String? {
        switch self {
        case .empty: "There is nothing to export: the diagram is empty."
        case .failed: "The export could not be created. A very large diagram at this scale may not fit in memory."
        }
    }
}

struct ExportOptions: Equatable {
    enum Format: CaseIterable, Identifiable {
        case drawio, svg, png, pdf
        var id: Self { self }
        var fileExtension: String {
            switch self {
            case .drawio: "drawio"
            case .svg: "svg"
            case .png: "png"
            case .pdf: "pdf"
            }
        }
        var title: String {
            switch self {
            case .drawio: "draw.io (.drawio)"
            case .svg: "SVG"
            case .png: "PNG"
            case .pdf: "PDF"
            }
        }
    }

    static let scaleRange: ClosedRange<CGFloat> = 1...8
    static let borderRange: ClosedRange<CGFloat> = 0...200

    var format: Format = .png
    var scale: CGFloat = 1
    var transparent = false
    var border: CGFloat = 10
    var selectionOnly = false
    var compressed = false

    init(format: Format = .png) { self.format = format }
}

/// Turns a page (or the selected part of it) into the bytes of an export file.
enum ExportService {
    static func export(
        _ file: DiagramFile, pageID: String, selection: Set<String>, palette: CanvasBackground, options: ExportOptions
    ) throws -> Data {
        let source = file.pages.first { $0.id == pageID } ?? file.pages[0]
        let useSelection = options.selectionOnly && !selection.isEmpty
        let page = useSelection ? subset(of: source, selection: selection) : source
        let scale = min(max(options.scale, ExportOptions.scaleRange.lowerBound), ExportOptions.scaleRange.upperBound)
        let border = min(max(options.border, ExportOptions.borderRange.lowerBound), ExportOptions.borderRange.upperBound)

        switch options.format {
        case .drawio:
            let output = useSelection ? DiagramFile(pages: [page], attributes: file.attributes) : file
            return try DrawioWriter.write(output, compressed: options.compressed)
        case .png:
            return try png(page, palette: palette, scale: scale, border: border, transparent: options.transparent)
        case .pdf:
            let renderer = DiagramRenderer(page: page, palette: palette)
            guard !isEmpty(renderer) else { throw ExportError.empty }
            guard let data = renderer.pdf(padding: border, transparent: options.transparent) else { throw ExportError.failed }
            return data
        case .svg:
            let output = useSelection ? DiagramFile(pages: [page], attributes: file.attributes) : file
            return try svg(page, content: output, palette: palette, scale: max(2, scale), border: border, transparent: options.transparent)
        }
    }

    /// A PNG for the pasteboard: the selection (or the whole page), twice the size, on the canvas background.
    static func pngForCopy(_ file: DiagramFile, pageID: String, selection: Set<String>, palette: CanvasBackground) throws -> Data {
        var options = ExportOptions(format: .png)
        options.scale = 2
        options.border = 8
        options.selectionOnly = true
        return try export(file, pageID: pageID, selection: selection, palette: palette, options: options)
    }

    // MARK: Pictures

    private static func isEmpty(_ renderer: DiagramRenderer) -> Bool {
        let bounds = renderer.contentBounds()
        return !(bounds.width > 0 || bounds.height > 0)
    }

    private static func png(_ page: DiagramPage, palette: CanvasBackground, scale: CGFloat, border: CGFloat, transparent: Bool) throws -> Data {
        let renderer = DiagramRenderer(page: page, palette: palette)
        guard !isEmpty(renderer) else { throw ExportError.empty }
        guard let data = renderer.bitmap(scale: scale, padding: border, transparent: transparent)?
            .representation(using: .png, properties: [:]) else { throw ExportError.failed }
        return data
    }

    /// An SVG whose `content` holds the whole diagram, so it reopens editable in Disegno and draw.io.
    /// The picture itself is an embedded PNG (a native vector SVG writer is a later step).
    private static func svg(
        _ page: DiagramPage, content: DiagramFile, palette: CanvasBackground, scale: CGFloat, border: CGFloat, transparent: Bool
    ) throws -> Data {
        let renderer = DiagramRenderer(page: page, palette: palette)
        guard !isEmpty(renderer) else { throw ExportError.empty }
        let area = renderer.contentBounds().insetBy(dx: -border, dy: -border)
        let picture = try png(page, palette: palette, scale: scale, border: border, transparent: transparent)
        let xml = String(data: try DrawioWriter.write(content, compressed: false), encoding: .utf8) ?? ""
        let width = number(area.width), height = number(area.height)
        let text = """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" version="1.1" width="\(width)px" height="\(height)px" viewBox="0 0 \(width) \(height)" content="\(escape(xml))">
        <image x="0" y="0" width="\(width)" height="\(height)" xlink:href="data:image/png;base64,\(picture.base64EncodedString())"/>
        </svg>
        """
        return Data(text.utf8)
    }

    private static func number(_ value: CGFloat) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.2f", Double(value))
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "\n", with: "&#xa;").replacingOccurrences(of: "\r", with: "&#xd;")
    }

    /// The page reduced to the selected cells (and what is inside them), as when copying them.
    private static func subset(of page: DiagramPage, selection: Set<String>) -> DiagramPage {
        guard let xml = Clipboard.xml(for: selection, in: page.model),
              var copy = try? DrawioReader.read(Data(xml.utf8)).file.pages.first else { return page }
        copy.id = page.id
        copy.name = page.name
        copy.extraAttributes = page.extraAttributes
        return copy
    }
}
