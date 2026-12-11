import Foundation
import Starling
import StarlingSyntax

/// `toy`'s colors, layered from the terminal's own background and foreground as the Apple apps layer
/// their fills over the window, so `toy` belongs to whatever theme it runs in. The canvas and the ink
/// are the terminal's own and never painted. Every ink keeps 4.5:1 on every surface it's drawn on,
/// and a mark keeps 3:1.
struct Theme: Equatable {
    let isDark: Bool
    /// The docked panes and the two bars.
    let panel: Color
    /// Chips, code, menus and the palette: the Apple apps' neutral fill.
    let raise: Color
    /// The row you're on.
    let selection: Color
    /// Your own messages.
    let yours: Color
    /// Rules and edges, never text.
    let rule: Color
    /// A request that waits on you.
    let request: Color
    /// A message that didn't send.
    let notSent: Color

    /// Placeholders, hints and times. There's no fainter ink.
    let secondary: Color
    let waiting: Color
    let finished: Color
    let unread: Color
    let error: Color
    let link: Color
    let added: Color
    let removed: Color
    /// Toy Box yellow, the accent of a server that hasn't chosen its own. An accent marks only where you are
    /// and never colors text.
    let accent: Color
    /// A request's edge.
    let requestEdge: Color

    /// The terminal's background, which marks are held to contrast with, or nil at a depth that paints
    /// no surfaces.
    private let canvas: RGB?
    /// The terminal's foreground, or nil at a depth that paints no surfaces.
    private let foreground: RGB?
    /// The surfaces the accent marks where you are on.
    private let accentSurfaces: [RGB]
    /// White in a dark theme and black in a light one, which a hue moves toward to gain contrast.
    private let contrasting: RGB

    /// The terminal's foreground, which outlines a channel's image in a hairline.
    var outline: Color { (foreground ?? contrasting).color }

    /// The colors at `depth`, from the terminal's own where it answered, and otherwise from macOS's
    /// appearance.
    init(background: Color?, foreground: Color?, colorScheme: ColorScheme?, depth: ColorDepth) {
        // Starling's paper and ink for the scheme, so a fade blends toward the same colors the theme is built on.
        let fallback = colorScheme == .light ? (RGB.white, RGB(0x1D1D1F)) : (RGB(0x1E1E1E), RGB(0xF2F2F2))
        let background = RGB(background) ?? fallback.0
        let foreground = RGB(foreground) ?? fallback.1
        isDark = background.luminance < foreground.luminance
        contrasting = isDark ? .white : .black
        guard depth > .ansi else {
            // Every surface sits on the canvas, and the hues are the terminal's own, or none at all.
            canvas = nil
            accentSurfaces = []
            (panel, raise, selection, yours, rule, request, notSent) = (.default, .default, .default, .default,
                                                                       .default, .default, .default)
            secondary = .default
            let ansi: (UInt8) -> Color = { depth == .none ? .default : .palette($0) }
            (waiting, finished, unread, error, link) = (ansi(3), ansi(2), ansi(12), ansi(1), ansi(12))
            (added, removed, self.accent, requestEdge) = (ansi(2), ansi(1), ansi(11), ansi(3))
            self.foreground = nil
            return
        }
        canvas = background
        self.foreground = foreground

        let isDark = isDark, contrasting = contrasting
        func surface(dark: Double, light: Double) -> RGB { background.mixed(with: foreground, isDark ? dark : light) }
        let panel = surface(dark: 0.04, light: 0.03)
        let raise = surface(dark: 0.07, light: 0.045)
        let selection = surface(dark: 0.12, light: 0.08)
        let yours = surface(dark: 0.10, light: 0.06)
        let request = background.mixed(with: Self.amber, isDark ? 0.1 : 0.09)
        let surfaces = [background, panel, raise, selection, yours, request]
        func ink(_ hue: RGB) -> Color { hue.legible(toward: contrasting, on: surfaces, ratio: 4.5).color }
        func ink(dark: UInt32, light: UInt32) -> Color { ink(RGB(isDark ? dark : light)) }

        (self.panel, self.raise, self.selection, self.yours) = (panel.color, raise.color, selection.color, yours.color)
        rule = surface(dark: 0.20, light: 0.15).color
        self.request = request.color
        notSent = background.mixed(with: Self.red, 0.1).color
        secondary = ink(foreground.mixed(with: background, 0.42))
        unread = ink(dark: 0x60A5FA, light: 0x3B82F6)
        finished = ink(dark: 0x34D399, light: 0x059669)
        waiting = ink(dark: 0xFBBF24, light: 0xB45309)
        error = ink(dark: 0xF87171, light: 0xDC2626)
        link = unread
        added = ink(dark: 0x4ADE80, light: 0x16A34A)
        removed = error
        accentSurfaces = [background, panel, raise, selection]
        accent = Self.toyBoxYellow.legible(toward: contrasting, on: accentSurfaces, ratio: 3).color
        requestEdge = Self.amber.legible(toward: contrasting, on: [request], ratio: 3).color
    }

    /// A surface or mark `shown` of the way from the canvas, as a request's wash fades once it's answered. Where no
    /// surfaces are painted it's there until it's half gone.
    func faded(_ color: Color, shown: Double) -> Color {
        guard let canvas, let color = RGB(color) else { return shown > 0.5 ? color : .default }
        return canvas.mixed(with: color, shown).color
    }

    /// How far the pointer's fill moves a surface toward the ink, a little less on light terminals.
    var hover: Double { isDark ? 0.04 : 0.03 }

    /// A surface as the pointer lights it, which a row keeps while what it opened under the pointer stays open. The
    /// default surface is the canvas.
    func lit(_ surface: Color) -> Color {
        guard let rgb = surface == .default ? canvas : RGB(surface), let ink = foreground else { return surface }
        return rgb.mixed(with: ink, hover).color
    }

    /// A server's own accent, `#` and six hex digits, held to 3:1 as a mark, or Toy Box yellow without one.
    func accent(_ hex: String?) -> Color {
        guard canvas != nil, let hue = RGB(hex: hex) else { return accent }
        return hue.legible(toward: contrasting, on: accentSurfaces, ratio: 3).color
    }

    /// Text on the accent, such as Find's current match: whichever of the canvas's color and the foreground contrasts
    /// more with it, and the accent moved away from that ink until the text keeps 4.5:1.
    func onAccent(_ accent: Color) -> (fill: Color, ink: Color) {
        guard let canvas, let foreground, let hue = RGB(accent) else { return (accent, .default) }
        let text = hue.contrast(with: canvas) >= hue.contrast(with: foreground) ? canvas : foreground
        let away: RGB = text.luminance < hue.luminance ? .white : .black
        return (hue.legible(toward: away, on: [text], ratio: 4.5).color, text.color)
    }

    /// An agent's or a channel's color as a mark, such as a spinner, held to 3:1 on `surface`, or on the
    /// canvas without one.
    func mark(_ hex: String, on surface: Color? = nil) -> Color { held(hex, on: surface, ratio: 3) }

    /// An agent's color as text, such as an @mention, held to 4.5:1 on `surface`, or on the canvas without one.
    func text(_ hex: String, on surface: Color? = nil) -> Color { held(hex, on: surface, ratio: 4.5) }

    private func held(_ hex: String, on surface: Color?, ratio: Double) -> Color {
        guard let canvas, let hue = RGB(hex: hex) else { return .default }
        return hue.legible(toward: contrasting, on: [RGB(surface) ?? canvas], ratio: ratio).color
    }

    /// The theme for the terminal the views run in, worked out once for each set of its colors.
    static func of(_ environment: EnvironmentValues) -> Theme {
        let key = Key(background: environment.background, foreground: environment.foreground,
                      colorScheme: environment.colorScheme, depth: environment.capabilities.colorDepth)
        if let theme = cache[key] { return theme }
        let theme = Theme(background: key.background, foreground: key.foreground, colorScheme: key.colorScheme,
                          depth: key.depth)
        cache[key] = theme
        return theme
    }

    private struct Key: Hashable {
        let background: Color?
        let foreground: Color?
        let colorScheme: ColorScheme
        let depth: ColorDepth
    }

    private static var cache: [Key: Theme] = [:]

    private static let amber = RGB(0xF59E0B)
    private static let red = RGB(0xEF4444)
    private static let toyBoxYellow = RGB(0xFACC15)
}

/// A color as its red, green and blue levels, for mixing and measuring contrast as WCAG does.
struct RGB: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    static let white = RGB(0xFFFFFF)
    static let black = RGB(0x000000)

    init(_ hex: UInt32) {
        (red, green, blue) = (Double(hex >> 16 & 0xFF), Double(hex >> 8 & 0xFF), Double(hex & 0xFF))
    }

    /// `#` and six hex digits, as the server writes its colors.
    init?(hex: String?) {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(value)
    }

    init?(_ color: Color?) {
        guard case .rgb(let red, let green, let blue)? = color else { return nil }
        (self.red, self.green, self.blue) = (Double(red), Double(green), Double(blue))
    }

    var color: Color { .rgb(UInt8(red), UInt8(green), UInt8(blue)) }

    /// This color moved `amount` of the way to `other`, each level rounded to a whole one.
    func mixed(with other: RGB, _ amount: Double) -> RGB {
        func level(_ from: Double, _ to: Double) -> Double { (from + (to - from) * amount).rounded() }
        var mixed = self
        (mixed.red, mixed.green, mixed.blue) = (level(red, other.red), level(green, other.green), level(blue, other.blue))
        return mixed
    }

    var luminance: Double {
        func linear(_ level: Double) -> Double {
            let value = level / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// This color, moved toward `toward` in 1% steps until it keeps `ratio` on every one of `surfaces`.
    func legible(toward: RGB, on surfaces: [RGB], ratio: Double) -> RGB {
        var color = self
        for step in 1...100 where surfaces.contains(where: { color.contrast(with: $0) < ratio }) {
            color = mixed(with: toward, Double(step) / 100)
        }
        return color
    }
}

extension EnvironmentValues {
    /// `toy`'s colors in this terminal, which a view reads with `@Environment(\.theme)`.
    var theme: Theme { Theme.of(self) }
}

extension Color {
    /// `#` and six hex digits, as the server writes its colors.
    init?(hex: String?) {
        guard let rgb = RGB(hex: hex) else { return nil }
        self = rgb.color
    }
}

extension Theme {
    /// How code blocks draw, as the design asks, in toy's two inks and the string color: keywords, headings and strong
    /// words in bold, strings and code spans in the string color, comments and Markdown's marks in the secondary ink,
    /// emphasis in italic and struck words struck. A link's label stays plain, since nothing in a code block opens.
    var syntax: SyntaxStyles {
        let (string, secondary) = (finished, secondary)
        return SyntaxStyles { kind, text in
            switch kind {
            case .keyword, .heading, .strong: text.bold()
            case .string, .codeSpan: text.foregroundStyle(string)
            case .comment, .linkDestination, .listMarker, .taskMarker, .quoteMarker, .fence:
                text.foregroundStyle(secondary)
            case .emphasis: text.italic()
            case .strikethrough: text.strikethrough()
            case .linkLabel: text
            }
        }
    }
}
