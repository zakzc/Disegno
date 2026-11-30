import CoreGraphics
import Testing
@testable import Disegno

struct ColorResolverTests {
    func hex(_ color: CGColor?) -> UInt32? {
        guard let color, let rgb = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let c = rgb.components, c.count >= 3 else { return nil }
        let r = UInt32((c[0] * 255).rounded()), g = UInt32((c[1] * 255).rounded()), b = UInt32((c[2] * 255).rounded())
        return r << 16 | g << 8 | b
    }

    @Test func explicitColorsAreDrawnAsWrittenOnEveryPalette() {
        for palette in CanvasBackground.allCases {
            #expect(hex(ColorResolver.resolve("#DAE8FC", role: .fill, palette: palette)) == 0xDAE8FC)
            #expect(hex(ColorResolver.resolve("#000000", role: .stroke, palette: palette)) == 0x000000)
        }
    }

    @Test func shortHexAndNamedColors() {
        #expect(hex(ColorResolver.resolve("#f0c", role: .fill, palette: .light)) == 0xFF00CC)
        #expect(hex(ColorResolver.resolve("white", role: .fill, palette: .dark)) == 0xFFFFFF)
        #expect(hex(ColorResolver.resolve("black", role: .fill, palette: .dark)) == 0x000000)
    }

    @Test func noneAndTransparentMeanNoColor() {
        #expect(ColorResolver.resolve("none", role: .fill, palette: .light) == nil)
        #expect(ColorResolver.resolve("transparent", role: .fill, palette: .light) == nil)
    }

    @Test func missingValueUsesTheRoleDefault() {
        #expect(hex(ColorResolver.resolve(nil, role: .stroke, palette: .light)) == CanvasBackground.light.arrowHex)
        #expect(hex(ColorResolver.resolve(nil, role: .font, palette: .dark)) == CanvasBackground.dark.arrowHex)
        #expect(hex(ColorResolver.resolve(nil, role: .fill, palette: .sepia)) == CanvasBackground.sepia.backgroundHex)
    }

    @Test func defaultFollowsThePaletteAndRole() {
        for palette in CanvasBackground.allCases {
            #expect(hex(ColorResolver.resolve("default", role: .stroke, palette: palette)) == palette.arrowHex)
            #expect(hex(ColorResolver.resolve("default", role: .font, palette: palette)) == palette.arrowHex)
            #expect(hex(ColorResolver.resolve("default", role: .fill, palette: palette)) == palette.backgroundHex)
        }
    }

    @Test func lightDarkPicksTheDarkVariantOnDarkAndSolarized() {
        let value = "light-dark(#FFFFFF, #121212)"
        #expect(hex(ColorResolver.resolve(value, role: .fill, palette: .dark)) == 0x121212)
        #expect(hex(ColorResolver.resolve(value, role: .fill, palette: .solarized)) == 0x121212)
    }

    @Test func lightDarkPicksTheLightVariantOnLightAndSepia() {
        let value = "light-dark(#FFFFFF,#121212)"
        #expect(hex(ColorResolver.resolve(value, role: .fill, palette: .light)) == 0xFFFFFF)
        #expect(hex(ColorResolver.resolve(value, role: .fill, palette: .sepia)) == 0xFFFFFF)
    }

    @Test func lightDarkCanContainDefaultAndNone() {
        #expect(ColorResolver.resolve("light-dark(none, #000000)", role: .fill, palette: .light) == nil)
        #expect(hex(ColorResolver.resolve("light-dark(default, #00FF00)", role: .stroke, palette: .light)) == CanvasBackground.light.arrowHex)
    }

    @Test func unreadableValuesFallBackToTheRoleDefault() {
        #expect(hex(ColorResolver.resolve("banana", role: .stroke, palette: .light)) == CanvasBackground.light.arrowHex)
        #expect(hex(ColorResolver.resolve("#12", role: .stroke, palette: .light)) == CanvasBackground.light.arrowHex)
        #expect(hex(ColorResolver.resolve("light-dark(#fff", role: .stroke, palette: .light)) == CanvasBackground.light.arrowHex)
    }

    @Test func arrowsStayReadableOnEveryPalette() {
        for palette in CanvasBackground.allCases {
            #expect(palette.contrastRatio >= 3, "\(palette)")
        }
    }
}
