import CoreGraphics
import Foundation
import ImageIO
import Starling
import UniformTypeIdentifiers

extension TerminalImage {
    /// A cell's size in pixels where the terminal doesn't say, as a 13-point SF Mono cell is.
    nonisolated static let usualCell = Size(columns: 8, rows: 17)

    /// What's drawn in `context`, as a PNG `size` cells big: an avatar or a picture.
    nonisolated convenience init?(_ context: CGContext, size: Size) {
        guard let image = context.makeImage() else { return nil }
        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        self.init(png: [UInt8](png as Data), size: size)
    }
}
