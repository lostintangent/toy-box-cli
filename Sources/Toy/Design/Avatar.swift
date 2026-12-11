import CoreGraphics
import Foundation
import Starling

/// An avatar as `toy` draws it on a canvas, as the Apple apps' `AvatarFace` and `ChannelMark` draw them, for
/// a terminal that draws Unicode placeholders: a circle or a rounded square of its fill, lit softly from the top, with
/// its mark stroked or its letter in its ink, or a channel's uploaded image filling the shape inside a hairline. Outside
/// its shape it's transparent, so the surface under it shows.
struct Avatar: Hashable {
    enum Shape: Hashable {
        /// An agent's.
        case circle
        /// A channel's, with corners 26% of its side.
        case roundedSquare
    }

    let shape: Shape
    let fill: Color
    /// How much of the fill shows, which is 15% for an agent with no avatar of its own.
    var fillOpacity = 1.0
    /// SVG path data in a 24-unit box, stroked 2.25 units wide at 64% of the side.
    var mark: String?
    /// Drawn bold at 42% of the side where there's no mark.
    var letter: String?
    let ink: Color
    /// A channel's uploaded image, which fills the shape in place of the fill and the mark.
    var picture: CGImage?
    /// The terminal's foreground, which outlines a picture in a hairline at 10%.
    var outline: Color?
    /// You, as the Apple apps' `person.crop.circle.fill` draws you: a person cut out of the fill.
    var isYou = false

    /// The avatar centered in 3 columns by `rows` rows of `cell` pixels: a square `min(3w, 2h) − w/2` on a side
    /// heading two rows, or `h − 2` inline on one, at `opacity`. Each is made once and kept while it's in use.
    func image(rows: Int, cell: Size, opacity: Double = 1) -> TerminalImage? {
        let key = Key(avatar: self, rows: rows, cell: cell, opacity: Int((opacity * 100).rounded()))
        return Self.made.image(key) { draw(rows: rows, cell: cell, opacity: opacity) }
    }

    private struct Key: Hashable {
        let avatar: Avatar
        let rows: Int
        let cell: Size
        let opacity: Int
    }

    private static let made = ImageCache<Key>(keeping: 256)

    private func draw(rows: Int, cell: Size, opacity: Double) -> TerminalImage? {
        let side = Double(rows >= 2 ? min(3 * cell.columns, 2 * cell.rows) - cell.columns / 2 : cell.rows - 2)
        guard side > 2 else { return nil }
        return ImageRenderer(content: Canvas { context, size in
            context.opacity = opacity
            context.drawLayer { layer in
                draw(in: &layer, rect: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side,
                                              height: side))
            }
        }, size: Size(columns: 3, rows: rows), cell: cell).image
    }

    /// Draws the avatar in `rect`, a square.
    func draw(in context: inout GraphicsContext, rect: CGRect) {
        guard let fill = RGB(fill), RGB(ink) != nil else { return }
        let side = rect.width
        let outline = switch shape {
        case .circle: Path(ellipseIn: rect)
        case .roundedSquare: Path(roundedRect: rect, cornerRadius: side * 0.26)
        }

        if let picture {
            // The image scaled to fill the shape, cut at its longer side, as the Apple apps fill theirs.
            var inside = context
            inside.clip(to: outline)
            let scale = max(side / Double(picture.width), side / Double(picture.height))
            let (pictureWidth, pictureHeight) = (Double(picture.width) * scale, Double(picture.height) * scale)
            inside.draw(Picture(cgImage: picture), in: CGRect(x: rect.midX - pictureWidth / 2,
                                                              y: rect.midY - pictureHeight / 2,
                                                              width: pictureWidth, height: pictureHeight))
            if let hairline = self.outline, RGB(hairline) != nil {
                let inset = rect.insetBy(dx: 0.5, dy: 0.5)
                var faint = context
                faint.opacity = 0.1
                faint.stroke(Path(roundedRect: inset, cornerRadius: inset.width * 0.26), with: .color(hairline))
            }
            return
        }

        // The fill, a little lighter at the top, as if lit from above.
        var lit = context
        lit.opacity = fillOpacity
        let top = Color.rgb(UInt8((fill.red + (255 - fill.red) * 0.12).rounded()),
                            UInt8((fill.green + (255 - fill.green) * 0.12).rounded()),
                            UInt8((fill.blue + (255 - fill.blue) * 0.12).rounded()))
        lit.fill(outline, with: .linearGradient(Gradient(colors: [top, self.fill]),
                                                startPoint: CGPoint(x: rect.midX, y: rect.minY),
                                                endPoint: CGPoint(x: rect.midX, y: rect.maxY)))

        if isYou {
            // A head and shoulders, cleared from the fill within its circle.
            var cut = context
            cut.clip(to: outline)
            cut.blendMode = .clear
            cut.fill(Path(ellipseIn: CGRect(x: rect.midX - side * 0.17, y: rect.minY + side * 0.21, width: side * 0.34,
                                            height: side * 0.34)), with: .color(ink))
            cut.fill(Path(ellipseIn: CGRect(x: rect.midX - side * 0.36, y: rect.maxY - side * 0.32, width: side * 0.72,
                                            height: side * 0.6)), with: .color(ink))
        } else if let mark, let path = try? SVGPath.parse(mark) {
            let scale = side * 0.64 / 24
            var stroked = context
            stroked.translateBy(x: rect.midX, y: rect.midY)
            stroked.scaleBy(x: scale, y: scale)
            stroked.translateBy(x: -12, y: -12)
            stroked.stroke(path, with: .color(ink),
                           style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
        } else if let letter {
            context.draw(Text(letter).font(.system(size: side * 0.42, weight: .bold)).foregroundStyle(ink),
                         at: CGPoint(x: rect.midX, y: rect.midY))
        }
    }
}
