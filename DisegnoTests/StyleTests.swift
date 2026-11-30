import Testing
@testable import Disegno

struct StyleTests {
    @Test func parsesKeyValuePairsInOrder() {
        let style = Style("rounded=1;whiteSpace=wrap;html=1;fillColor=#dae8fc;")
        #expect(style.entries.map(\.key) == ["rounded", "whiteSpace", "html", "fillColor"])
        #expect(style["fillColor"] == "#dae8fc")
        #expect(style.baseName == nil)
    }

    @Test func firstBareTokenIsTheBaseName() {
        let style = Style("ellipse;fillColor=#fff;")
        #expect(style.baseName == "ellipse")
        #expect(style["fillColor"] == "#fff")
    }

    @Test func otherBareTokensAreKeptInPlace() {
        let text = "shape=x;whiteSpace;strokeWidth=2;"
        #expect(Style(text).serialized() == text)
    }

    @Test func keepsUnknownKeysAndOrderOnSerialize() {
        let text = "ellipse;myCustomKey=abc;fillColor=none;zzz=1;"
        #expect(Style(text).serialized() == text)
    }

    @Test func keepsEmptyValues() {
        let style = Style("fillColor=;strokeColor=none;")
        #expect(style["fillColor"] == "")
        #expect(style.serialized() == "fillColor=;strokeColor=none;")
    }

    @Test func splitsOnTheFirstEqualsOnly() {
        let style = Style("image=data:image/png,a=b==;")
        #expect(style["image"] == "data:image/png,a=b==")
    }

    @Test func missingTrailingSemicolonIsAdded() {
        #expect(Style("a=1;b=2").serialized() == "a=1;b=2;")
    }

    @Test func emptyAndSemicolonOnlyStringsAreEmptyStyles() {
        #expect(Style("").entries.isEmpty)
        #expect(Style(";;;").entries.isEmpty)
        #expect(Style("").serialized() == "")
    }

    @Test func lastDuplicateWins() {
        let style = Style("a=1;a=2;")
        #expect(style["a"] == "2")
        #expect(style.serialized() == "a=1;a=2;")
    }

    @Test func setReplacesInPlaceOrAppends() {
        var style = Style("a=1;b=2;")
        style["a"] = "9"
        style["c"] = "3"
        #expect(style.serialized() == "a=9;b=2;c=3;")
    }

    @Test func settingNilRemovesTheKey() {
        var style = Style("a=1;b=2;a=3;")
        style["a"] = nil
        #expect(style.serialized() == "b=2;")
    }

    @Test func baseNameCanBeChanged() {
        var style = Style("ellipse;a=1;")
        style.baseName = "rhombus"
        #expect(style.serialized() == "rhombus;a=1;")
        style.baseName = nil
        #expect(style.serialized() == "a=1;")
    }
}
