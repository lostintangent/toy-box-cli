import CoreGraphics
import Starling

/// A one-cell mark drawn from one of design.md's paths, as the Mac's SF Symbols are, where avatars draw as images: the
/// pin before a pinned channel's time, the folder before a channel's folder, and the terminal on an agent waiting on a
/// command. It's in `ink` and transparent around it. Everywhere else it's `fallback`.
struct Symbol: View, Equatable {
    enum Name: Hashable {
        /// The Mac's `pin.fill`, on a 20 by 28 grid.
        case pin
        /// The Mac's folder token, filled as `folder.fill` is, on a 20 by 16 grid.
        case folder
        /// The Mac's `terminal`, with its `>_` cut out, on a 20 by 16 grid.
        case terminal

        fileprivate var path: String {
            switch self {
            case .pin:
                "M4 0H16C17.2 0 17.8 1.2 17.1 2.1C15.4 3.6 13.6 4.6 13.6 6.6V10.2C17.6 11.4 20 14 20 16.6C20 17.4 19.4 18 18.6 18H10.8V26.8C10.8 27.5 10.4 28 10 28C9.6 28 9.2 27.5 9.2 26.8V18H1.4C0.6 18 0 17.4 0 16.6C0 14 2.4 11.4 6.4 10.2V6.6C6.4 4.6 4.6 3.6 2.9 2.1C2.2 1.2 2.8 0 4 0Z"
            case .folder:
                "M0 2.4C0 1.1 1.1 0 2.4 0H7.1C7.8 0 8.4 0.3 8.9 0.8L10.5 2.6H17.6C18.9 2.6 20 3.7 20 5V13.6C20 14.9 18.9 16 17.6 16H2.4C1.1 16 0 14.9 0 13.6Z"
            case .terminal:
                "M2.4 0H17.6C18.9 0 20 1.1 20 2.4V13.6C20 14.9 18.9 16 17.6 16H2.4C1.1 16 0 14.9 0 13.6V2.4C0 1.1 1.1 0 2.4 0ZM3.7 5.4L6.5 8.2L3.7 11L5 12.3L9.1 8.2L5 4.1ZM10 10.6V12.4H16V10.6Z"
            }
        }
    }

    let name: Name
    let ink: Color
    let fallback: String

    @Environment(\.capabilities) private var capabilities
    @Environment(\.cellPixels) private var cellPixels

    /// Whether a terminal with `capabilities` draws symbols, and avatars, as images.
    static func drawsImages(_ capabilities: Capabilities) -> Bool {
        capabilities.kittyGraphics && capabilities.colorDepth > .ansi
    }

    var body: some View {
        let cell = cellPixels ?? TerminalImage.usualCell
        if Self.drawsImages(capabilities), let image = Self.image(name, ink: ink, cell: cell) {
            Image(image, faded: { Self.image(name, ink: ink, cell: cell, opacity: $0) ?? image })
        } else {
            Text(fallback).foregroundStyle(ink)
        }
    }

    /// Each is made once and kept while it's in use, by the cell, the ink and the opacity, as avatars are.
    static func image(_ name: Name, ink: Color, cell: Size, opacity: Double = 1) -> TerminalImage? {
        let key = Key(name: name, ink: ink, cell: cell, opacity: Int((opacity * 100).rounded()))
        return made.image(key) { draw(name, ink: ink, cell: cell, opacity: opacity) }
    }

    private static func draw(_ name: Name, ink: Color, cell: Size, opacity: Double) -> TerminalImage? {
        guard let rgb = RGB(ink), let shape = try? SVGPath.parse(name.path),
              let context = Avatar.context(width: cell.columns, height: cell.rows) else { return nil }
        let (columns, rows) = (Double(cell.columns), Double(cell.rows))
        context.setAlpha(opacity)
        context.setFillColor(CGColor(srgbRed: rgb.red / 255, green: rgb.green / 255, blue: rgb.blue / 255, alpha: 1))
        // SVG runs down the page, and CoreGraphics up it, from each mark's top left.
        func fill(left: Double, top: Double, scale: Double, rule: CGPathFillRule) {
            context.saveGState()
            context.translateBy(x: left, y: rows - top)
            context.scaleBy(x: scale, y: -scale)
            context.addPath(shape)
            context.fillPath(using: rule)
            context.restoreGState()
        }
        switch name {
        case .pin:
            // 60% of the cell tall and centered in it, its needle on a pixel's center and at least one wide, so it
            // never fades to gray.
            let scale = rows * 0.6 / 28
            let needle = (columns - 20 * scale) / 2 + 10 * scale
            let top = (rows - 28 * scale) / 2
            fill(left: (columns - 20 * scale) / 2 + (needle.rounded(.down) + 0.5 - needle), top: top, scale: scale,
                 rule: .winding)
            let width = max(1, (1.6 * scale).rounded())
            context.fill(CGRect(x: needle.rounded(.down) + 0.5 - width / 2, y: rows - top - 28 * scale, width: width,
                                height: 10 * scale))
        case .folder, .terminal:
            // 90% of the cell wide, as wide as a letter is, centered and 4% of the cell below center, so it sits on
            // the text's middle.
            let scale = columns * 0.9 / 20
            fill(left: (columns - 20 * scale) / 2, top: (rows - 16 * scale) / 2 + rows * 0.04, scale: scale,
                 rule: .evenOdd)
        }
        return TerminalImage(context, size: Size(columns: 1, rows: 1))
    }

    private struct Key: Hashable {
        let name: Name
        let ink: Color
        let cell: Size
        let opacity: Int
    }

    private static let made = ImageCache<Key>(keeping: 32)
}

/// A channel's folder on its row in the list, as the Mac's folder token shows it: the folder's symbol, a space and its
/// name where symbols draw as images, and everywhere else the name with a trailing `/`, as `ls -F` marks a folder.
struct Folder: View, Equatable {
    let name: String
    let ink: Color

    @Environment(\.capabilities) private var capabilities

    var body: some View {
        if Symbol.drawsImages(capabilities) {
            HStack(spacing: 0) {
                Symbol(name: .folder, ink: ink, fallback: "")
                Text(" ")
                Text(name).foregroundStyle(ink).lineLimit(1).truncationMode(.tail)
            }
        } else {
            Text(name + "/").foregroundStyle(ink).lineLimit(1).truncationMode(.tail)
        }
    }
}
