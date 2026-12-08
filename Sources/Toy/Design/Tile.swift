import Starling
import ToyBoxKit

/// An avatar in cells: two cells of the avatar's fill with its initial on it, rounded at its ends by half
/// blocks, so it reads about as wide as it's tall. Without colors it's the initial in reverse video.
struct Tile: View, Equatable {
    let initial: String
    let fill: Color
    let ink: Color

    init(initial: String, fill: Color, ink: Color) {
        self.initial = initial
        self.fill = fill
        self.ink = ink
    }

    /// The cyan of a channel with no avatar of its own.
    static let channelFill = "#0891B2"

    /// A channel's tile: its initial on its avatar's fill, or `#` on the Apple apps' cyan without one.
    init(_ channel: Channel) {
        switch channel.avatar {
        case .mark(let avatar)?:
            initial = Self.initial(of: channel.name)
            fill = Color(hex: avatar.color) ?? Color(hex: Self.channelFill)!
            ink = Color(hex: avatar.resolvedInk) ?? .rgb(255, 255, 255)
        case .image?:
            initial = Self.initial(of: channel.name)
            fill = Color(hex: Self.channelFill)!
            ink = .rgb(255, 255, 255)
        case nil:
            initial = "#"
            fill = Color(hex: Self.channelFill)!
            ink = .rgb(255, 255, 255)
        }
    }

    @Environment(\.capabilities) private var capabilities

    var body: some View {
        if capabilities.colorDepth > .ansi {
            Text("\(Text("▐").foregroundStyle(fill))\(Text(initial).bold().foregroundStyle(ink).background(fill))\(Text("▌").foregroundStyle(fill))")
        } else {
            Text(" \(Text(initial).bold()) ").foregroundStyle(fill).inverse()
        }
    }

    static func == (lhs: Tile, rhs: Tile) -> Bool {
        (lhs.initial, lhs.fill, lhs.ink) == (rhs.initial, rhs.fill, rhs.ink)
    }

    /// A name's first letter, uppercased, as the Apple apps mark an avatar without a mark, or `#` for a
    /// name that doesn't start with one a single cell holds.
    static func initial(of name: String) -> String {
        guard let first = name.trimmingCharacters(in: .whitespaces).first, ColumnWidth.of(first) == 1 else { return "#" }
        return first.uppercased()
    }
}

extension Color {
    /// `#` and six hex digits, as the server writes its colors.
    init?(hex: String?) {
        guard let rgb = RGB(hex: hex) else { return nil }
        self = rgb.color
    }
}
