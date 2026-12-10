import CoreGraphics
import Starling

/// A one-cell mark drawn from one of design.md's paths on a 20 by 16 grid, as the Mac's SF Symbols are, where avatars
/// draw as images: the folder before a channel's folder, and the terminal on an agent waiting on a command. It's 90%
/// of the cell wide, as wide as a letter is, centered and 4% of the cell below center so it sits on the text's middle,
/// in `ink` and transparent around it. Everywhere else it's `fallback`.
struct Symbol: View, Equatable {
    enum Name: Hashable {
        /// The Mac's folder token, filled as `folder.fill` is.
        case folder
        /// The Mac's `terminal`, with its `>_` cut out.
        case terminal

        fileprivate var path: String {
            switch self {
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

    /// Each is made once and kept while it's in use, by the cell, the ink and the opacity, as the pin is.
    static func image(_ name: Name, ink: Color, cell: Size, opacity: Double = 1) -> TerminalImage? {
        let key = Key(name: name, ink: ink, cell: cell, opacity: Int((opacity * 100).rounded()))
        return made.image(key) { draw(name, ink: ink, cell: cell, opacity: opacity) }
    }

    private static func draw(_ name: Name, ink: Color, cell: Size, opacity: Double) -> TerminalImage? {
        guard let rgb = RGB(ink), let shape = try? SVGPath.parse(name.path),
              let context = Avatar.context(width: cell.columns, height: cell.rows) else { return nil }
        let scale = Double(cell.columns) * 0.9 / 20
        let left = (Double(cell.columns) - 20 * scale) / 2
        let top = (Double(cell.rows) - 16 * scale) / 2 + Double(cell.rows) * 0.04
        context.setAlpha(opacity)
        context.setFillColor(CGColor(srgbRed: rgb.red / 255, green: rgb.green / 255, blue: rgb.blue / 255, alpha: 1))
        // SVG runs down the page, and CoreGraphics up it.
        context.translateBy(x: left, y: Double(cell.rows) - top)
        context.scaleBy(x: scale, y: -scale)
        context.addPath(shape)
        context.fillPath(using: .evenOdd)
        return TerminalImage(context, size: Size(columns: 1, rows: 1))
    }

    private struct Key: Hashable {
        let name: Name
        let ink: Color
        let cell: Size
        let opacity: Int
    }

    private static let made = ImageCache<Key>(keeping: 16)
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
