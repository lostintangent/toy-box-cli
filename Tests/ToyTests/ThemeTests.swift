import Foundation
import Starling
import Testing
@testable import Toy

struct ThemeTests {
    private func hex(_ color: Color) -> String {
        guard case .rgb(let red, let green, let blue) = color else { return "\(color)" }
        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    /// design.md's table of surfaces and inks, for Ghostty's default dark and Terminal.app's light.
    @Test(arguments: [
        (0x282C34, 0xFFFFFF, ["#31343C", "#373B42", "#42454C", "#3E4148", "#53565D", "#3D3730", "#3C2E36",
                              "#B1B2B5", "#FBBF24", "#34D399", "#7DB5FB", "#FA9696"]),
        (0xFFFFFF, 0x000000, ["#F7F7F7", "#F4F4F4", "#EBEBEB", "#F0F0F0", "#D9D9D9", "#FEF6E9", "#FDECEC",
                              "#6A6A6A", "#AB4F09", "#047854", "#2F68C5", "#CD2323"]),
    ])
    func matchesTheDesign(background: UInt32, foreground: UInt32, expected: [String]) {
        let theme = Theme(background: Color(hex: background), foreground: Color(hex: foreground), colorScheme: nil,
                          depth: .truecolor)
        let colors = [theme.panel, theme.raise, theme.selection, theme.yours, theme.rule, theme.request, theme.notSent,
                      theme.secondary, theme.waiting, theme.finished, theme.unread, theme.error]
        #expect(colors.map(hex) == expected)
    }

    @Test func theAccentDeepensOnWhiteToStayAMark() {
        let theme = Theme(background: Color(hex: 0xFFFFFF), foreground: Color(hex: 0), colorScheme: nil, depth: .truecolor)
        #expect(hex(theme.accent) == "#A0830D")
    }

    @Test func sixteenColorsPaintNoSurfacesAndUseTheTerminalsOwnHues() {
        let theme = Theme(background: Color(hex: 0x282C34), foreground: Color(hex: 0xFFFFFF), colorScheme: nil, depth: .ansi)
        #expect([theme.panel, theme.selection, theme.request, theme.secondary] == [.default, .default, .default, .default])
        #expect([theme.waiting, theme.finished, theme.unread, theme.error] == [.palette(3), .palette(2), .palette(12), .palette(1)])
    }

    /// An image is made once while it's used or still shown, and one nothing shows lets go of its bytes once others
    /// have taken its place among the recently used.
    @Test func imagesNothingShowsLetGoOfTheirBytes() {
        let cache = ImageCache<Int>(keeping: 4)
        let make = { TerminalImage(png: [0], size: Size(columns: 1, rows: 1)) }
        let shown = cache.image(0, make: make)
        weak let unshown = cache.image(1, make: make)
        #expect(cache.image(0) { nil } === shown)
        for key in 2..<20 { _ = cache.image(key, make: make) }
        #expect(unshown == nil)
        #expect(cache.image(0) { nil } === shown)
    }
}
