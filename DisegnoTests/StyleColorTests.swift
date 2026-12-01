import Testing
@testable import Disegno

struct StyleColorTests {
    @Test func parsesSixAndThreeDigitHex() {
        #expect(StyleColor.rgb(from: "#ff8000")?.red == 1 && StyleColor.rgb(from: "#ff8000")?.blue == 0)
        #expect(StyleColor.rgb(from: "#f00")?.red == 1)
        #expect(StyleColor.rgb(from: "FF0000") == StyleColor.rgb(from: "#ff0000"))
    }

    @Test func refusesNamesAndBrokenValues() {
        #expect(StyleColor.rgb(from: "none") == nil)
        #expect(StyleColor.rgb(from: "default") == nil)
        #expect(StyleColor.rgb(from: "#12") == nil)
        #expect(StyleColor.rgb(from: "#gggggg") == nil)
    }

    @Test func writesUppercaseHexAndClamps() {
        #expect(StyleColor.hex(red: 1, green: 0.5, blue: 0) == "#FF8000")
        #expect(StyleColor.hex(red: 2, green: -1, blue: 0) == "#FF0000")
    }
}
