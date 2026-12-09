import Starling
import ToyBoxClient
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
    /// A channel's uploaded image, which stands in for its avatar once it's loaded, and whose average color fills the
    /// tile.
    var picture: Picture?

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
    /// its mark in a rounded square of its fill, or a white `#` on the cyan. An uploaded image, its `picture`, is the
    /// avatar itself once it's loaded, and its average color is the tile's fill, with the initial on the cyan until
    /// then.
    init(_ channel: Channel, picture: Picture? = nil, rows: Int = 1) {
        self.rows = rows
        self.picture = picture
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
    @Environment(\.theme) private var theme

    var body: some View {
        let cell = cellPixels ?? MessageParts.Attachments.usualCell
        let loaded = picture.flatMap { ChannelImages.shared.image($0) }
        let avatar = loaded.map {
            Avatar(shape: .roundedSquare, fill: $0.fill, ink: $0.ink, picture: $0.image, outline: theme.outline)
        } ?? avatar
        if capabilities.kittyGraphics, capabilities.colorDepth > .ansi, let avatar,
           let image = avatar.image(rows: rows, cell: cell) {
            Image(image, faded: { avatar.image(rows: rows, cell: cell, opacity: $0) ?? image })
        } else {
            VStack(alignment: .leading, spacing: 0) {
                tile(fill: loaded?.fill ?? fill, ink: loaded?.ink ?? ink)
                if rows > 1 { Text("   ") }
            }
        }
    }

    private func tile(fill: Color, ink: Color) -> Text {
        if capabilities.colorDepth > .ansi {
            Text("\(Text("▐").foregroundStyle(fill))\(Text(initial).bold().foregroundStyle(ink).background(fill))\(Text("▌").foregroundStyle(fill))")
        } else {
            Text(" \(Text(initial).bold()) ").foregroundStyle(fill).inverse()
        }
    }

    static func == (lhs: Tile, rhs: Tile) -> Bool {
        (lhs.initial, lhs.fill, lhs.ink, lhs.avatar, lhs.rows) == (rhs.initial, rhs.fill, rhs.ink, rhs.avatar, rhs.rows)
            && lhs.picture == rhs.picture
    }

    /// A channel's uploaded image, at its address on its server.
    struct Picture: Equatable {
        let address: String
        let api: ChannelAPI

        /// The channel's image on `api`'s server, or nil when its avatar isn't one.
        init?(_ channel: Channel, api: ChannelAPI) {
            guard case .image(let address)? = channel.avatar else { return nil }
            self.address = address
            self.api = api
        }

        static func == (lhs: Picture, rhs: Picture) -> Bool {
            lhs.address == rhs.address && lhs.api.baseURL == rhs.api.baseURL
        }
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
