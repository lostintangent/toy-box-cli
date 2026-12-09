import CoreGraphics
import Starling

/// A pinned channel's pin, before its time in the list. Where avatars draw as images it's the Mac's `pin.fill` in one
/// cell, filled in `ink` and transparent around it, and everywhere else it's `⍒`.
struct Pin: View, Equatable {
    let ink: Color

    @Environment(\.capabilities) private var capabilities
    @Environment(\.cellPixels) private var cellPixels

    var body: some View {
        let cell = cellPixels ?? TerminalImage.usualCell
        if capabilities.kittyGraphics, capabilities.colorDepth > .ansi, let image = Self.image(ink, cell: cell) {
            Image(image, faded: { Self.image(ink, cell: cell, opacity: $0) ?? image })
        } else {
            Text(Glyphs.pin).foregroundStyle(ink)
        }
    }

    static func == (lhs: Pin, rhs: Pin) -> Bool { lhs.ink == rhs.ink }

    /// design.md's path for `pin.fill`, on a 20 by 28 grid.
    private static let path = "M4 0H16C17.2 0 17.8 1.2 17.1 2.1C15.4 3.6 13.6 4.6 13.6 6.6V10.2C17.6 11.4 20 14 20 16.6C20 17.4 19.4 18 18.6 18H10.8V26.8C10.8 27.5 10.4 28 10 28C9.6 28 9.2 27.5 9.2 26.8V18H1.4C0.6 18 0 17.4 0 16.6C0 14 2.4 11.4 6.4 10.2V6.6C6.4 4.6 4.6 3.6 2.9 2.1C2.2 1.2 2.8 0 4 0Z"

    /// The pin 60% of the cell tall and centered in it, its needle on a whole pixel and at least one wide, so it never
    /// fades to gray. Each is made once and kept while it's in use, by the cell, the ink and the opacity, as avatars are.
    static func image(_ ink: Color, cell: Size, opacity: Double = 1) -> TerminalImage? {
        let key = Key(ink: ink, cell: cell, opacity: Int((opacity * 100).rounded()))
        return made.image(key) { draw(ink, cell: cell, opacity: opacity) }
    }

    private static func draw(_ ink: Color, cell: Size, opacity: Double) -> TerminalImage? {
        guard let rgb = RGB(ink), let shape = try? SVGPath.parse(path),
              let context = Avatar.context(width: cell.columns, height: cell.rows) else { return nil }
        let scale = Double(cell.rows) * 0.6 / 28
        // The needle's center sits on a pixel's center.
        let needle = (Double(cell.columns) - 20 * scale) / 2 + 10 * scale
        let left = (Double(cell.columns) - 20 * scale) / 2 + (needle.rounded(.down) + 0.5 - needle)
        let top = (Double(cell.rows) - 28 * scale) / 2
        context.setAlpha(opacity)
        context.setFillColor(CGColor(srgbRed: rgb.red / 255, green: rgb.green / 255, blue: rgb.blue / 255, alpha: 1))
        context.saveGState()
        // SVG runs down the page, and CoreGraphics up it.
        context.translateBy(x: left, y: Double(cell.rows) - top)
        context.scaleBy(x: scale, y: -scale)
        context.addPath(shape)
        context.fillPath()
        context.restoreGState()
        let width = max(1, (1.6 * scale).rounded())
        context.fill(CGRect(x: needle.rounded(.down) + 0.5 - width / 2, y: Double(cell.rows) - top - 28 * scale,
                            width: width, height: 10 * scale))
        return TerminalImage(context, size: Size(columns: 1, rows: 1))
    }

    private struct Key: Hashable {
        let ink: Color
        let cell: Size
        let opacity: Int
    }

    private static let made = ImageCache<Key>(keeping: 16)
}
