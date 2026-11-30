import Foundation

/// The four canvas palettes from Sereia, with the same colors. `arrowHex` is the ink color:
/// lines, arrows and text that a diagram leaves at `default`.
///
/// | Palette   | Ink          |
/// |-----------|--------------|
/// | Dark      | light gray   |
/// | Light     | dark gray    |
/// | Solarized | green        |
/// | Sepia     | red          |
enum CanvasBackground: String, CaseIterable, Identifiable, Sendable {
    case dark, light, solarized, sepia

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .solarized: "Solarized"
        case .sepia: "Sepia"
        }
    }

    /// Background color as 0xRRGGBB.
    var backgroundHex: UInt32 {
        switch self {
        case .dark: 0x1E1E1E
        case .light: 0xF5F5F5
        case .solarized: 0x002B36
        case .sepia: 0xD8C3A0
        }
    }

    /// Ink color (lines, arrows, text) as 0xRRGGBB.
    var arrowHex: UInt32 {
        switch self {
        case .dark: 0xBDBDBD
        case .light: 0x4A4A4A
        case .solarized: 0x859900
        case .sepia: 0x9C2F2F
        }
    }

    /// Dark palettes use the dark variant of `light-dark()` colors.
    var isDark: Bool { self == .dark || self == .solarized }

    /// The grid dots are the ink color, faded.
    static let gridDotOpacity = 0.35

    /// WCAG contrast ratio between the ink and the background. It must stay at 3 : 1 or better.
    var contrastRatio: Double { contrast(with: arrowHex) }

    func contrast(with hex: UInt32) -> Double {
        let first = Self.luminance(backgroundHex), second = Self.luminance(hex)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        func channel(_ value: UInt32) -> Double {
            let srgb = Double(value) / 255
            return srgb <= 0.03928 ? srgb / 12.92 : pow((srgb + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel((hex >> 16) & 0xFF) + 0.7152 * channel((hex >> 8) & 0xFF) + 0.0722 * channel(hex & 0xFF)
    }
}
