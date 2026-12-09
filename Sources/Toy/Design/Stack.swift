import CoreGraphics
import Starling

/// Up to three avatars in a row, the first in front, as the iPhone's `AgentAvatarStack` draws who's working. It takes
/// two columns for each and one more in every form, so text never moves when one stands in for another. Where the
/// terminal draws Unicode placeholders it's one image of overlapping faces. Everywhere else the first tile is whole and
/// each later one is tucked behind the one before it, `▐A▌I▌K▌`, and without colors the initials stand in reverse
/// video a column apart.
struct Stack: View, Equatable {
    let tiles: [Tile]

    init(_ tiles: [Tile]) {
        self.tiles = Array(tiles.prefix(3))
    }

    @Environment(\.capabilities) private var capabilities
    @Environment(\.cellPixels) private var cellPixels

    var body: some View {
        let cell = cellPixels ?? TerminalImage.usualCell
        let avatars = tiles.compactMap(\.avatar)
        if capabilities.kittyGraphics, capabilities.colorDepth > .ansi, avatars.count == tiles.count,
           let image = Self.image(avatars, cell: cell) {
            Image(image, faded: { Self.image(avatars, cell: cell, opacity: $0) ?? image })
        } else if capabilities.colorDepth > .ansi {
            tiles.indices.reduce(Text("")) { text, index in
                let tile = tiles[index]
                let edge = Text(index == 0 ? "▐" : "").foregroundStyle(tile.fill)
                return Text("\(text)\(edge)\(Text(tile.initial).bold().foregroundStyle(tile.ink).background(tile.fill))\(Text("▌").foregroundStyle(tile.fill))")
            }
        } else {
            tiles.reduce(Text(" ")) { text, tile in
                Text("\(text)\(Text(tile.initial).bold().foregroundStyle(tile.fill).inverse()) ")
            }
        }
    }

    /// The faces in `2n + 1` columns of one row of `cell` pixels, as the iPhone draws them: `h − 2` pixels across, each
    /// overlapping the one before by a fifth of a face, with a gap 7.5% of a face cut around the one in front so the
    /// surface shows through. Each is made once and kept while it's in use.
    static func image(_ avatars: [Avatar], cell: Size, opacity: Double = 1) -> TerminalImage? {
        let key = Key(avatars: avatars, cell: cell, opacity: Int((opacity * 100).rounded()))
        return made.image(key) { draw(avatars, cell: cell, opacity: opacity) }
    }

    private static func draw(_ avatars: [Avatar], cell: Size, opacity: Double) -> TerminalImage? {
        let columns = 2 * avatars.count + 1
        let side = Double(cell.rows - 2), step = side * 0.8, gap = side * 0.075
        guard side > 2, let context = Avatar.context(width: columns * cell.columns, height: cell.rows) else { return nil }
        let left = (Double(columns * cell.columns) - (side + step * Double(avatars.count - 1))) / 2
        let bottom = (Double(cell.rows) - side) / 2
        context.setAlpha(opacity)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        // The last is drawn first, behind the rest, and each in front clears a ring around itself before it's drawn.
        for (index, avatar) in avatars.enumerated().reversed() {
            let rect = CGRect(x: left + step * Double(index), y: bottom, width: side, height: side)
            if index < avatars.count - 1 {
                context.saveGState()
                context.setBlendMode(.clear)
                context.fillEllipse(in: rect.insetBy(dx: -gap, dy: -gap))
                context.restoreGState()
            }
            avatar.draw(in: context, rect: rect)
        }
        context.endTransparencyLayer()
        return TerminalImage(context, size: Size(columns: columns, rows: 1))
    }

    static func == (lhs: Stack, rhs: Stack) -> Bool { lhs.tiles == rhs.tiles }

    /// The faces a stack of `count` may show, most first, as the Apple apps' `AgentAvatarStack.faceLimits` gives
    /// them: three at most, then fewer only while what's left out counts at least two, since `+1` is no narrower than
    /// the face it stands for.
    static func faceLimits(for count: Int) -> [Int] {
        guard count > 0 else { return [] }
        let full = min(count, 3)
        return [full] + (1..<full).reversed().filter { count - $0 >= 2 }
    }

    private struct Key: Hashable {
        let avatars: [Avatar]
        let cell: Size
        let opacity: Int
    }

    private static let made = ImageCache<Key>(keeping: 64)
}
