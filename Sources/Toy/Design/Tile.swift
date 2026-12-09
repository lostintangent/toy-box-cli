import Starling
import ToyBoxKit

/// An avatar in cells. Where the terminal draws Unicode placeholders it's the real avatar, heading `rows` rows of
/// three columns. Everywhere else it's a tile: two cells of the avatar's fill with its initial on it, rounded at its
/// ends by half blocks, so it reads about as wide as it's tall, and without colors the initial in reverse video. Both
/// take the same columns, so text never moves when one stands in for the other.
struct Tile: View, Equatable {
    let initial: String
    let fill: Color
    let ink: Color
    /// The avatar it stands in for.
    var avatar: Avatar?
    /// The rows the avatar heads: two beside a name and the line under it, or one inline.
    var rows = 1

    init(initial: String, fill: Color, ink: Color, avatar: Avatar? = nil, rows: Int = 1) {
        self.initial = initial
        self.fill = fill
        self.ink = ink
        self.avatar = avatar
        self.rows = rows
    }

    /// The cyan of a channel with no avatar of its own.
    static let channelFill = "#0891B2"

    /// A channel's tile: its initial on its avatar's fill, or `#` on the Apple apps' cyan without one. Its avatar is
    /// its mark in a rounded square of its fill, or a white `#` on the cyan.
    init(_ channel: Channel, rows: Int = 1) {
        self.rows = rows
        switch channel.avatar {
        case .mark(let avatar)?:
            initial = Self.initial(of: channel.name)
            fill = Color(hex: avatar.color) ?? Color(hex: Self.channelFill)!
            ink = Color(hex: avatar.resolvedInk) ?? .rgb(255, 255, 255)
            self.avatar = Avatar(shape: .roundedSquare, fill: fill, mark: avatar.mark, ink: ink)
        case .image?:
            initial = Self.initial(of: channel.name)
            fill = Color(hex: Self.channelFill)!
            ink = .rgb(255, 255, 255)
        case nil:
            initial = "#"
            fill = Color(hex: Self.channelFill)!
            ink = .rgb(255, 255, 255)
            avatar = Avatar(shape: .roundedSquare, fill: fill, letter: "#", ink: ink)
        }
    }

    @Environment(\.capabilities) private var capabilities
    @Environment(\.cellPixels) private var cellPixels

    var body: some View {
        let cell = cellPixels ?? MessageParts.Attachments.usualCell
        if capabilities.kittyGraphics, capabilities.colorDepth > .ansi, let avatar,
           let image = avatar.image(rows: rows, cell: cell) {
            Image(image, faded: { avatar.image(rows: rows, cell: cell, opacity: $0) ?? image })
        } else {
            VStack(alignment: .leading, spacing: 0) {
                tile
                if rows > 1 { Text("   ") }
            }
        }
    }

    private var tile: Text {
        if capabilities.colorDepth > .ansi {
            Text("\(Text("▐").foregroundStyle(fill))\(Text(initial).bold().foregroundStyle(ink).background(fill))\(Text("▌").foregroundStyle(fill))")
        } else {
            Text(" \(Text(initial).bold()) ").foregroundStyle(fill).inverse()
        }
    }

    static func == (lhs: Tile, rhs: Tile) -> Bool {
        (lhs.initial, lhs.fill, lhs.ink, lhs.avatar, lhs.rows) == (rhs.initial, rhs.fill, rhs.ink, rhs.avatar, rhs.rows)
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
