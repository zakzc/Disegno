import AppKit
import Testing
@testable import Disegno

struct HTMLLabelTests {
    let base = LabelFont(name: "Helvetica", size: 12, bold: false, italic: false, underline: false, strikethrough: false)
    let ink = NSColor(srgbRed: 0.1, green: 0.2, blue: 0.3, alpha: 1)

    func parse(_ html: String) -> NSAttributedString {
        HTMLLabel.attributedString(from: html, base: base, color: ink)
    }

    func font(at index: Int, in text: NSAttributedString) -> NSFont? {
        text.attribute(.font, at: index, effectiveRange: nil) as? NSFont
    }

    func isBold(_ font: NSFont?) -> Bool { font.map { NSFontManager.shared.traits(of: $0).contains(.boldFontMask) } ?? false }
    func isItalic(_ font: NSFont?) -> Bool { font.map { NSFontManager.shared.traits(of: $0).contains(.italicFontMask) } ?? false }

    @Test func plainTextKeepsTheBaseStyle() {
        let text = parse("Hello")
        #expect(text.string == "Hello")
        #expect(font(at: 0, in: text)?.pointSize == 12)
        #expect(!isBold(font(at: 0, in: text)))
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == ink)
    }

    @Test func boldItalicAndUnderlineApplyToTheirRunOnly() {
        let text = parse("a<b>b</b><i>c</i><u>d</u>e")
        #expect(text.string == "abcde")
        #expect(!isBold(font(at: 0, in: text)))
        #expect(isBold(font(at: 1, in: text)))
        #expect(isItalic(font(at: 2, in: text)))
        #expect(text.attribute(.underlineStyle, at: 3, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(text.attribute(.underlineStyle, at: 4, effectiveRange: nil) == nil)
    }

    @Test func strongAndEmAreBoldAndItalic() {
        let text = parse("<strong>a</strong><em>b</em>")
        #expect(isBold(font(at: 0, in: text)))
        #expect(isItalic(font(at: 1, in: text)))
    }

    @Test func nestedTagsCombine() {
        let text = parse("<b><i>x</i></b>")
        #expect(isBold(font(at: 0, in: text)) && isItalic(font(at: 0, in: text)))
    }

    @Test func lineBreaksAndBlocksBecomeNewlines() {
        #expect(parse("a<br>b<br/>c").string == "a\nb\nc")
        #expect(parse("<div>a</div><div>b</div>").string == "a\nb")
        #expect(parse("<p>a</p><p>b</p>").string == "a\nb")
    }

    @Test func listItemsGetBullets() {
        #expect(parse("<ul><li>one</li><li>two</li></ul>").string == "• one\n• two")
    }

    @Test func fontTagSetsColorSizeAndFace() {
        let text = parse(##"<font color="#FF0000" size="5" face="Courier">x</font>"##)
        let color = text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(color?.usingColorSpace(.sRGB)?.redComponent == 1)
        #expect(font(at: 0, in: text)?.pointSize == 24)
        #expect(font(at: 0, in: text)?.familyName == "Courier")
    }

    @Test func spanStyleSetsColorSizeWeightAndFamily() {
        let text = parse(#"<span style="color: #00ff00; font-size: 20px; font-weight: bold; font-style: italic;">x</span>"#)
        let color = text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(color?.usingColorSpace(.sRGB)?.greenComponent == 1)
        #expect(font(at: 0, in: text)?.pointSize == 20)
        #expect(isBold(font(at: 0, in: text)) && isItalic(font(at: 0, in: text)))
    }

    @Test func entitiesAreDecoded() {
        #expect(parse("a &amp; b &lt;c&gt; &quot;d&quot; &#65;&#x42;").string == "a & b <c> \"d\" AB")
        #expect(parse("a&nbsp;b").string == "a\u{00A0}b")
    }

    @Test func commonNamedEntitiesAreDecoded() {
        #expect(parse("&laquo;interface&raquo;").string == "«interface»")
        #expect(parse("&copy; &reg; &hellip; &ndash; &mdash; &bull; &deg; &euro;").string == "© ® … – — • ° €")
        #expect(parse("&larr; &rarr;").string == "← →")
    }

    @Test func unsupportedTagsKeepTheirText() {
        #expect(parse("<table><tr><td>cell</td></tr></table>").string.contains("cell"))
        #expect(parse("<custom attr=\"1\">kept</custom>").string == "kept")
    }

    @Test func linksKeepTheirText() {
        #expect(parse(#"<a href="https://example.com">site</a>"#).string == "site")
    }

    @Test func brokenMarkupDoesNotCrash() {
        for html in ["<b>unclosed", "</b>stray", "<", "a < b", "<<>>", "<b <i>x", "&unknown; &", ""] {
            _ = parse(html)
        }
        #expect(parse("a < b").string == "a < b")
    }

    @Test func plainLabelsAreNotParsed() {
        let text = HTMLLabel.plain("<b>x</b>\nline", base: base, color: ink)
        #expect(text.string == "<b>x</b>\nline")
    }
}
