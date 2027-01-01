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

    /// The terminal's background and foreground, or nil at a depth that paints no surfaces. Marks are held to contrast
    /// with the background.
    private let canvas: Color?
    private let ink: Color?

    /// The terminal's foreground, which outlines a channel's image in a hairline.
    var outline: Color { ink ?? Color(hex: isDark ? 0xFFFFFF : 0) }

    /// The colors at `depth`, from the terminal's own background and foreground.
    init(canvas: Color, ink: Color, isDark: Bool, depth: ColorDepth) {
        self.isDark = isDark
        guard depth > .ansi else {
            // Every surface sits on the canvas, and the hues are the terminal's own, or none at all.
            (self.canvas, self.ink) = (nil, nil)
            (panel, raise, selection, yours, rule, request, notSent) = (.default, .default, .default, .default,
                                                                       .default, .default, .default)
            secondary = .default
            let ansi: (UInt8) -> Color = { depth == .none ? .default : .palette($0) }
            (waiting, finished, unread, error, link) = (ansi(3), ansi(2), ansi(12), ansi(1), ansi(12))
            (added, removed, accent, requestEdge) = (ansi(2), ansi(1), ansi(11), ansi(3))
            return
        }
        (self.canvas, self.ink) = (canvas, ink)
        func surface(dark: Double, light: Double) -> Color { canvas.mix(with: ink, by: isDark ? dark : light) }
        panel = surface(dark: 0.04, light: 0.03)
        raise = surface(dark: 0.07, light: 0.045)
        selection = surface(dark: 0.12, light: 0.08)
        yours = surface(dark: 0.10, light: 0.06)
        rule = surface(dark: 0.20, light: 0.15)
        request = canvas.mix(with: Self.amber, by: isDark ? 0.1 : 0.09)
        notSent = canvas.mix(with: Color(hex: 0xEF4444), by: 0.1)
        let surfaces = [canvas, panel, raise, selection, yours, request]
        func text(dark: UInt32, light: UInt32) -> Color { Color(hex: isDark ? dark : light).legible(on: surfaces) }
        secondary = ink.mix(with: canvas, by: 0.42).legible(on: surfaces)
        unread = text(dark: 0x60A5FA, light: 0x3B82F6)
        finished = text(dark: 0x34D399, light: 0x059669)
        waiting = text(dark: 0xFBBF24, light: 0xB45309)
        error = text(dark: 0xF87171, light: 0xDC2626)
        added = text(dark: 0x4ADE80, light: 0x16A34A)
        (link, removed) = (unread, error)
        accent = Self.toyBoxYellow.legible(on: [canvas, panel, raise, selection], ratio: 3)
        requestEdge = Self.amber.legible(on: [request], ratio: 3)
    }

    /// A surface or mark `shown` of the way from the canvas, as a request's wash fades once it's answered. Where no
    /// surfaces are painted it's there until it's half gone.
    func faded(_ color: Color, shown: Double) -> Color {
        canvas.map { $0.mix(with: color, by: shown) } ?? (shown > 0.5 ? color : .default)
    }

    /// How far the pointer's fill moves a surface toward the ink, a little less on light terminals.
    var hover: Double { isDark ? 0.04 : 0.03 }

    /// A surface as the pointer lights it, which a row keeps while what it opened under the pointer stays open. The
    /// default surface is the canvas.
    func lit(_ surface: Color) -> Color {
        guard let canvas, let ink else { return surface }
        return (surface == .default ? canvas : surface).mix(with: ink, by: hover)
    }

    /// A server's own accent, `#` and six hex digits, held to 3:1 as a mark, or Toy Box yellow without one.
    func accent(_ hex: String?) -> Color {
        guard let canvas, let hue = Color(hex: hex) else { return accent }
        return hue.legible(on: [canvas, panel, raise, selection], ratio: 3)
    }

    /// Text on the accent, such as Find's current match: whichever of the canvas's color and the foreground contrasts
    /// more with it, and the accent moved away from that ink until the text keeps 4.5:1.
    func onAccent(_ accent: Color) -> (fill: Color, ink: Color) {
        guard let canvas, let ink else { return (accent, .default) }
        let text = accent.contrast(with: canvas) >= accent.contrast(with: ink) ? canvas : ink
        return (accent.legible(on: [text]), text)
    }

    /// An agent's or a channel's color as a mark, such as a spinner, held to 3:1 on `surface`, or on the
    /// canvas without one.
    func mark(_ hex: String, on surface: Color? = nil) -> Color { held(hex, on: surface, ratio: 3) }

    /// An agent's color as text, such as an @mention, held to 4.5:1 on `surface`, or on the canvas without one.
    func text(_ hex: String, on surface: Color? = nil) -> Color { held(hex, on: surface, ratio: 4.5) }

    private func held(_ hex: String, on surface: Color?, ratio: Double) -> Color {
        guard let canvas, let hue = Color(hex: hex) else { return .default }
        return hue.legible(on: [surface ?? canvas], ratio: ratio)
    }

    /// The theme for the terminal the views run in, worked out once for each set of its colors.
    static func of(_ environment: EnvironmentValues) -> Theme {
        let key = Key(canvas: environment.paper, ink: environment.ink, isDark: environment.colorScheme == .dark,
                      depth: environment.capabilities.colorDepth)
        if let theme = cache[key] { return theme }
        let theme = Theme(canvas: key.canvas, ink: key.ink, isDark: key.isDark, depth: key.depth)
        cache[key] = theme
        return theme
    }

    private struct Key: Hashable {
        let canvas: Color
        let ink: Color
        let isDark: Bool
        let depth: ColorDepth
    }

    private static var cache: [Key: Theme] = [:]

    private static let amber = Color(hex: 0xF59E0B)
    private static let toyBoxYellow = Color(hex: 0xFACC15)
}

extension EnvironmentValues {
    /// `toy`'s colors in this terminal, which a view reads with `@Environment(\.theme)`.
    var theme: Theme { Theme.of(self) }
}

extension Color {
    /// `#` and six hex digits, as the server writes its colors.
    init?(hex: String?) {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(hex: value)
    }

    /// Whether its red, green and blue are known, as an image needs.
    var isExact: Bool { if case .rgb = self { true } else { false } }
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
