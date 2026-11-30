import CoreGraphics

extension Style {
    /// A numeric style value, or `fallback` when missing or not a number.
    func number(_ key: String, _ fallback: CGFloat) -> CGFloat {
        guard let text = self[key], let value = Double(text), value.isFinite else { return fallback }
        return CGFloat(value)
    }

    /// `true` only for the value `1`, as draw.io writes flags.
    func flag(_ key: String) -> Bool { self[key] == "1" }
}
