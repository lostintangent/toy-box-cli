import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Starling
import UniformTypeIdentifiers

/// An avatar as `toy` rasterizes it with CoreGraphics, as the Apple apps' `AvatarFace` and `ChannelMark` draw them, for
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

    /// The avatar centered in 3 columns by `rows` rows of `cell` pixels: a square `min(3w, 2h) − w/2` on a side
    /// heading two rows, or `h − 2` inline on one, at `opacity`. Each is made once and kept.
    func image(rows: Int, cell: Size, opacity: Double = 1) -> TerminalImage? {
        let key = Key(avatar: self, rows: rows, cell: cell, opacity: Int((opacity * 100).rounded()))
        if let image = Self.made[key] { return image }
        let image = draw(rows: rows, cell: cell, opacity: opacity)
        Self.made[key] = image
        return image
    }

    private struct Key: Hashable {
        let avatar: Avatar
        let rows: Int
        let cell: Size
        let opacity: Int
    }

    private static var made: [Key: TerminalImage?] = [:]

    private func draw(rows: Int, cell: Size, opacity: Double) -> TerminalImage? {
        let (width, height) = (3 * cell.columns, rows * cell.rows)
        let side = Double(rows >= 2 ? min(3 * cell.columns, 2 * cell.rows) - cell.columns / 2 : cell.rows - 2)
        guard side > 2, let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let fill = Self.components(fill), let ink = Self.components(ink) else { return nil }
        let rect = CGRect(x: (Double(width) - side) / 2, y: (Double(height) - side) / 2, width: side, height: side)
        let outline = switch shape {
        case .circle: CGPath(ellipseIn: rect, transform: nil)
        case .roundedSquare: CGPath(roundedRect: rect, cornerWidth: side * 0.26, cornerHeight: side * 0.26, transform: nil)
        }
        context.setAlpha(opacity)
        context.beginTransparencyLayer(auxiliaryInfo: nil)

        if let picture {
            // The image scaled to fill the shape, cut at its longer side, as the Apple apps fill theirs.
            context.saveGState()
            context.addPath(outline)
            context.clip()
            context.interpolationQuality = .high
            let scale = max(side / Double(picture.width), side / Double(picture.height))
            let (pictureWidth, pictureHeight) = (Double(picture.width) * scale, Double(picture.height) * scale)
            context.draw(picture, in: CGRect(x: rect.midX - pictureWidth / 2, y: rect.midY - pictureHeight / 2,
                                             width: pictureWidth, height: pictureHeight))
            context.restoreGState()
            if let hairline = self.outline.flatMap(Self.components) {
                let inset = rect.insetBy(dx: 0.5, dy: 0.5)
                context.addPath(CGPath(roundedRect: inset, cornerWidth: inset.width * 0.26, cornerHeight: inset.width * 0.26,
                                       transform: nil))
                context.setStrokeColor(CGColor(srgbRed: hairline[0], green: hairline[1], blue: hairline[2], alpha: 0.1))
                context.setLineWidth(1)
                context.strokePath()
            }
            context.endTransparencyLayer()
            return Self.image(of: context, rows: rows)
        }

        // The fill, a little lighter at the top, as if lit from above.
        context.saveGState()
        context.addPath(outline)
        context.clip()
        let top = fill.map { $0 + (1 - $0) * 0.12 }
        let colors = [CGColor(srgbRed: top[0], green: top[1], blue: top[2], alpha: fillOpacity),
                      CGColor(srgbRed: fill[0], green: fill[1], blue: fill[2], alpha: fillOpacity)] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.maxY),
                                       end: CGPoint(x: rect.midX, y: rect.minY), options: [])
        }
        context.restoreGState()

        let inkColor = CGColor(srgbRed: ink[0], green: ink[1], blue: ink[2], alpha: 1)
        if let mark, let path = try? SVGPath.parse(mark) {
            let scale = side * 0.64 / 24
            context.saveGState()
            // SVG runs down the page, and CoreGraphics up it.
            context.translateBy(x: rect.midX, y: rect.midY)
            context.scaleBy(x: scale, y: -scale)
            context.translateBy(x: -12, y: -12)
            context.addPath(path)
            context.setLineWidth(2.25)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(inkColor)
            context.strokePath()
            context.restoreGState()
        } else if let letter {
            let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, side * 0.42, nil)
                ?? CTFontCreateWithName("Helvetica-Bold" as CFString, side * 0.42, nil)
            let text = NSAttributedString(string: letter, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): inkColor,
            ])
            let line = CTLineCreateWithAttributedString(text)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            context.textPosition = CGPoint(x: rect.midX - bounds.midX, y: rect.midY - bounds.midY)
            CTLineDraw(line, context)
        }
        context.endTransparencyLayer()
        return Self.image(of: context, rows: rows)
    }

    /// What's drawn in `context`, as a PNG 3 columns wide and `rows` tall.
    private static func image(of context: CGContext, rows: Int) -> TerminalImage? {
        guard let image = context.makeImage() else { return nil }
        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return TerminalImage(png: [UInt8](png as Data), size: Size(columns: 3, rows: rows))
    }

    private static func components(_ color: Color) -> [Double]? {
        guard case .rgb(let red, let green, let blue) = color else { return nil }
        return [Double(red) / 255, Double(green) / 255, Double(blue) / 255]
    }
}
