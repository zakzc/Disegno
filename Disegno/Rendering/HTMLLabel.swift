import AppKit

struct LabelFont: Equatable, Sendable {
    var name: String
    var size: CGFloat
    var bold: Bool
    var italic: Bool
    var underline: Bool
    var strikethrough: Bool

    var nsFont: NSFont {
        var font = NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size)
        if bold { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
        if italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
        return font
    }
}

/// Converts the common subset of draw.io's HTML labels (`html=1`) to an attributed string:
/// `b i u s br div p ul li font span a` and entities. Other tags are dropped and their text kept.
/// The original HTML stays in the model; this only affects drawing.
enum HTMLLabel {
    private struct State {
        var font: LabelFont
        var color: NSColor
    }

    static func plain(_ text: String, base: LabelFont, color: NSColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: attributes(State(font: base, color: color)))
    }

    static func attributedString(from html: String, base: LabelFont, color: NSColor) -> NSAttributedString {
        var parser = Parser(state: State(font: base, color: color))
        parser.run(Array(html))
        return parser.output
    }

    private static func attributes(_ state: State) -> [NSAttributedString.Key: Any] {
        var result: [NSAttributedString.Key: Any] = [
            .font: state.font.nsFont,
            .foregroundColor: state.color,
        ]
        if state.font.underline { result[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if state.font.strikethrough { result[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return result
    }

    private static let blockTags: Set<String> = [
        "div", "p", "ul", "ol", "li", "h1", "h2", "h3", "h4", "h5", "h6", "table", "tr", "blockquote", "pre",
    ]
    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "laquo": "«", "raquo": "»", "copy": "©", "reg": "®", "trade": "™", "hellip": "…",
        "ndash": "–", "mdash": "—", "bull": "•", "middot": "·", "lsquo": "‘", "rsquo": "’",
        "ldquo": "“", "rdquo": "”", "deg": "°", "plusmn": "±", "times": "×", "divide": "÷",
        "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓", "euro": "€", "pound": "£",
        "yen": "¥", "cent": "¢", "para": "¶", "sect": "§", "iexcl": "¡", "iquest": "¿",
    ]
    private static let htmlSizes: [Int: CGFloat] = [1: 10, 2: 13, 3: 16, 4: 18, 5: 24, 6: 32, 7: 48]

    private struct Parser {
        var output = NSMutableAttributedString()
        var state: State
        var stack: [(tag: String, saved: State)] = []
        var pendingBreak = false

        init(state: State) { self.state = state }

        mutating func run(_ chars: [Character]) {
            var index = 0
            while index < chars.count {
                let char = chars[index]
                if char == "<", index + 1 < chars.count, isTagStart(chars[index + 1]),
                   let end = chars[index...].firstIndex(of: ">") {
                    handleTag(String(chars[(index + 1)..<end]))
                    index = end + 1
                } else if char == "&", let (decoded, next) = entity(chars, at: index) {
                    append(decoded)
                    index = next
                } else {
                    var run = String(char)
                    index += 1
                    while index < chars.count, chars[index] != "<", chars[index] != "&" {
                        run.append(chars[index])
                        index += 1
                    }
                    append(run)
                }
            }
        }

        private func isTagStart(_ char: Character) -> Bool {
            char.isLetter || char == "/" || char == "!"
        }

        // MARK: Text

        private mutating func append(_ text: String, keepSpaces: Bool = false) {
            var text = text
            if !keepSpaces {
                text = text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\t" })
                    .joined(separator: " ")
                while text.contains("  ") { text = text.replacingOccurrences(of: "  ", with: " ") }
            }
            let atLineStart = output.length == 0 || output.string.hasSuffix("\n") || pendingBreak
            if atLineStart { text = String(text.drop(while: { $0 == " " })) }
            guard !text.isEmpty else { return }
            resolveBreak()
            output.append(NSAttributedString(string: text, attributes: HTMLLabel.attributes(state)))
        }

        private mutating func resolveBreak() {
            if pendingBreak, output.length > 0, !output.string.hasSuffix("\n") {
                output.append(NSAttributedString(string: "\n", attributes: HTMLLabel.attributes(state)))
            }
            pendingBreak = false
        }

        // MARK: Tags

        private mutating func handleTag(_ raw: String) {
            if raw.hasPrefix("!") { return }
            let isClosing = raw.hasPrefix("/")
            let body = isClosing ? String(raw.dropFirst()) : raw
            let name = String(body.prefix(while: { !$0.isWhitespace && $0 != "/" })).lowercased()
            let attributes = isClosing ? [:] : parseAttributes(String(body.dropFirst(name.count)))

            if isClosing {
                close(name)
            } else {
                open(name, attributes)
                if body.hasSuffix("/") && name != "br" { close(name) }
            }
        }

        private mutating func open(_ name: String, _ attributes: [String: String]) {
            if name == "br" {
                resolveBreak()
                output.append(NSAttributedString(string: "\n", attributes: HTMLLabel.attributes(state)))
                return
            }
            let saved = state
            var changed = true
            switch name {
            case "b", "strong": state.font.bold = true
            case "i", "em": state.font.italic = true
            case "u": state.font.underline = true
            case "s", "strike", "del": state.font.strikethrough = true
            case "font": applyFont(attributes)
            case "span": applyCSS(attributes["style"] ?? "")
            case "h1", "h2", "h3", "h4", "h5", "h6": state.font.bold = true
            default: changed = false
            }
            if HTMLLabel.blockTags.contains(name) {
                pendingBreak = true
                if name == "li" {
                    resolveBreak()
                    output.append(NSAttributedString(string: "• ", attributes: HTMLLabel.attributes(state)))
                }
                changed = true
            }
            if changed { stack.append((name, saved)) }
        }

        private mutating func close(_ name: String) {
            guard let index = stack.lastIndex(where: { $0.tag == name }) else { return }
            state = stack[index].saved
            stack.removeSubrange(index...)
            if HTMLLabel.blockTags.contains(name) { pendingBreak = true }
        }

        private mutating func applyFont(_ attributes: [String: String]) {
            if let color = attributes["color"].flatMap(ColorResolver.explicit).flatMap(NSColor.init(cgColor:)) {
                state.color = color
            }
            if let size = attributes["size"].flatMap({ Int($0) }), let points = HTMLLabel.htmlSizes[size] {
                state.font.size = points
            }
            if let face = attributes["face"], !face.isEmpty { state.font.name = firstFamily(face) }
        }

        private mutating func applyCSS(_ css: String) {
            for declaration in css.split(separator: ";") {
                let parts = declaration.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2 else { continue }
                let value = parts[1]
                switch parts[0].lowercased() {
                case "color":
                    if let color = ColorResolver.explicit(value).flatMap(NSColor.init(cgColor:)) { state.color = color }
                case "font-size":
                    if let size = cssLength(value) { state.font.size = size }
                case "font-weight":
                    state.font.bold = value == "bold" || (Int(value) ?? 0) >= 600
                case "font-style":
                    state.font.italic = value == "italic" || value == "oblique"
                case "font-family":
                    state.font.name = firstFamily(value)
                case "text-decoration", "text-decoration-line":
                    if value.contains("underline") { state.font.underline = true }
                    if value.contains("line-through") { state.font.strikethrough = true }
                default:
                    break
                }
            }
        }

        private func cssLength(_ value: String) -> CGFloat? {
            let number = value.prefix(while: { $0.isNumber || $0 == "." })
            guard let amount = Double(number), amount > 0 else { return nil }
            return value.hasSuffix("pt") ? CGFloat(amount * 4 / 3) : CGFloat(amount)
        }

        private func firstFamily(_ list: String) -> String {
            let first = list.split(separator: ",").first.map(String.init) ?? list
            return first.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        }

        private func parseAttributes(_ text: String) -> [String: String] {
            var result: [String: String] = [:]
            let chars = Array(text)
            var index = 0
            while index < chars.count {
                while index < chars.count, chars[index].isWhitespace || chars[index] == "/" { index += 1 }
                let nameStart = index
                while index < chars.count, !chars[index].isWhitespace, chars[index] != "=", chars[index] != "/" { index += 1 }
                let name = String(chars[nameStart..<index]).lowercased()
                guard !name.isEmpty else { break }
                while index < chars.count, chars[index].isWhitespace { index += 1 }
                guard index < chars.count, chars[index] == "=" else { result[name] = ""; continue }
                index += 1
                while index < chars.count, chars[index].isWhitespace { index += 1 }
                var value = ""
                if index < chars.count, chars[index] == "\"" || chars[index] == "'" {
                    let quote = chars[index]
                    index += 1
                    while index < chars.count, chars[index] != quote { value.append(chars[index]); index += 1 }
                    index += 1
                } else {
                    while index < chars.count, !chars[index].isWhitespace { value.append(chars[index]); index += 1 }
                }
                result[name] = value
            }
            return result
        }

        // MARK: Entities

        private func entity(_ chars: [Character], at start: Int) -> (String, Int)? {
            guard let semicolon = chars[start...].prefix(12).firstIndex(of: ";") else { return nil }
            let name = String(chars[(start + 1)..<semicolon])
            if let text = HTMLLabel.namedEntities[name] { return (text, semicolon + 1) }
            if name.hasPrefix("#") {
                let digits = name.dropFirst()
                let code = digits.hasPrefix("x") || digits.hasPrefix("X")
                    ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
                if let code, let scalar = Unicode.Scalar(code) { return (String(Character(scalar)), semicolon + 1) }
            }
            return nil
        }
    }
}

extension HTMLLabel {
    /// The reverse of `attributedString`: edited rich text back to the small HTML subset draw.io labels use.
    /// Only what differs from the cell's base style is written (`<b>`, `<i>`, `<u>`, `<s>`, color, size).
    static func html(from text: NSAttributedString, base: LabelFont, color baseColor: NSColor) -> String {
        var output = ""
        let whole = NSRange(location: 0, length: text.length)
        text.enumerateAttributes(in: whole, options: []) { attributes, range, _ in
            var open = "", close = ""
            func wrap(_ start: String, _ end: String) {
                open += start
                close = end + close
            }

            let font = attributes[.font] as? NSFont
            let traits = font.map { NSFontManager.shared.traits(of: $0) } ?? []
            let bold = traits.contains(.boldFontMask), italic = traits.contains(.italicFontMask)
            if bold && !base.bold { wrap("<b>", "</b>") }
            if italic && !base.italic { wrap("<i>", "</i>") }
            if attributes[.underlineStyle] != nil && !base.underline { wrap("<u>", "</u>") }
            if attributes[.strikethroughStyle] != nil && !base.strikethrough { wrap("<s>", "</s>") }
            if !bold && base.bold { wrap(#"<span style="font-weight: normal;">"#, "</span>") }
            if let font, abs(font.pointSize - base.size) > 0.01 {
                wrap("<font style=\"font-size: \(Int(font.pointSize.rounded()))px;\">", "</font>")
            }
            if let color = attributes[.foregroundColor] as? NSColor, differs(color, baseColor) {
                wrap("<font color=\"\(hex(color))\">", "</font>")
            }

            let slice = (text.string as NSString).substring(with: range)
            output += open + escape(slice) + close
        }
        return output
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\u{00A0}", with: "&nbsp;")
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
    }

    private static func components(_ color: NSColor) -> (CGFloat, CGFloat, CGFloat)? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
    }

    private static func differs(_ a: NSColor, _ b: NSColor) -> Bool {
        guard let x = components(a), let y = components(b) else { return false }
        return abs(x.0 - y.0) > 0.004 || abs(x.1 - y.1) > 0.004 || abs(x.2 - y.2) > 0.004
    }

    private static func hex(_ color: NSColor) -> String {
        guard let c = components(color) else { return "#000000" }
        func byte(_ value: CGFloat) -> Int { Int((value * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.0), byte(c.1), byte(c.2))
    }
}
