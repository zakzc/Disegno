import SwiftUI

extension Color {
    /// A color from a 0xRRGGBB value.
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension CanvasBackground {
    var backgroundColor: Color { Color(hex: backgroundHex) }
    var arrowColor: Color { Color(hex: arrowHex) }

    /// The Mac's appearance picks the starting palette of a new diagram: Dark or Light.
    @MainActor
    static var systemDefault: CanvasBackground {
        NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }
}
