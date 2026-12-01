import CoreGraphics
import Foundation

/// Turns a draw.io color value into a color for the current palette.
enum ColorResolver {
    enum Role {
        case fill, stroke, font
    }

    /// `nil` means "draw nothing" (`none`, `transparent`).
    /// A missing or unreadable value gives the role's default for the palette.
    static func resolve(_ value: String?, role: Role, palette: CanvasBackground) -> CGColor? {
        guard let value else { return defaultColor(role, palette) }
        // Diagrams repeat a few colors across thousands of cells, so the parsed result is remembered.
        let key = "\(role)|\(palette.rawValue)|\(value)" as NSString
        if let hit = cache.object(forKey: key) { return hit.color }
        let color = parse(value, role: role, palette: palette)
        cache.setObject(Resolved(color), forKey: key)
        return color
    }

    /// Holds a resolved color, which may be "draw nothing".
    private final class Resolved {
        let color: CGColor?
        init(_ color: CGColor?) { self.color = color }
    }
    private nonisolated(unsafe) static let cache: NSCache<NSString, Resolved> = {
        let cache = NSCache<NSString, Resolved>()
        cache.countLimit = 2_000
        return cache
    }()

    private static func parse(_ value: String, role: Role, palette: CanvasBackground) -> CGColor? {
        let text = value.trimmingCharacters(in: .whitespaces)

        switch text.lowercased() {
        case "none", "transparent":
            return nil
        case "default":
            return defaultColor(role, palette)
        default:
            break
        }

        if text.lowercased().hasPrefix("light-dark("), text.hasSuffix(")") {
            let inner = String(text.dropFirst("light-dark(".count).dropLast())
            guard let comma = topLevelComma(inner) else { return defaultColor(role, palette) }
            let light = String(inner[..<comma]), dark = String(inner[inner.index(after: comma)...])
            return resolve(palette.isDark ? dark : light, role: role, palette: palette)
        }

        return explicit(text) ?? defaultColor(role, palette)
    }

    /// A color written as `#RGB`, `#RRGGBB`, `#RRGGBBAA` or a basic name; `nil` for anything else.
    static func explicit(_ text: String) -> CGColor? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return parseHex(trimmed) ?? namedColors[trimmed.lowercased()]
    }

    static func color(hex: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    private static func defaultColor(_ role: Role, _ palette: CanvasBackground) -> CGColor {
        switch role {
        case .fill: color(hex: palette.backgroundHex)
        case .stroke, .font: color(hex: palette.arrowHex)
        }
    }

    private static func topLevelComma(_ text: String) -> String.Index? {
        var depth = 0
        for index in text.indices {
            switch text[index] {
            case "(": depth += 1
            case ")": depth -= 1
            case "," where depth == 0: return index
            default: break
            }
        }
        return nil
    }

    private static func parseHex(_ text: String) -> CGColor? {
        guard text.hasPrefix("#") else { return nil }
        var digits = String(text.dropFirst())
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6 || digits.count == 8, let number = UInt32(digits, radix: 16) else { return nil }
        if digits.count == 6 { return color(hex: number) }
        return color(hex: number >> 8, alpha: CGFloat(number & 0xFF) / 255)
    }

    private static let namedColors: [String: CGColor] = [
        "black": color(hex: 0x000000), "white": color(hex: 0xFFFFFF), "red": color(hex: 0xFF0000),
        "green": color(hex: 0x008000), "blue": color(hex: 0x0000FF), "yellow": color(hex: 0xFFFF00),
        "orange": color(hex: 0xFFA500), "gray": color(hex: 0x808080), "grey": color(hex: 0x808080),
    ]
}
