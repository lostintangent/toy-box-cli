import CoreGraphics
import Foundation
import ImageIO
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit
import UniformTypeIdentifiers

/// The pictures a channel's messages carry, as images made for the terminal's cells. Each is kept by the attachment,
/// the box it may fill and the cell's size in pixels, so a resize or a new font makes it again at that size. One sent
/// inline decodes as it's first drawn, and any other loads through ToyBoxClient's attachment cache and draws once
/// it's in.
@Observable
final class Pictures {
    /// A picture ready to draw, and the size of its file for its caption.
    struct Picture {
        let image: TerminalImage
        let bytes: Int?
    }

    struct Key: Hashable {
        let identity: String
        /// The most cells it may fill.
        let box: Size
        /// A cell's size in pixels.
        let cell: Size
    }

    /// Moves each time a picture that loaded in the background is ready, which is all a view observes of them.
    private(set) var arrivals = 0
    @ObservationIgnored private var made: [Key: Picture] = [:]
    @ObservationIgnored private var started: Set<Key> = []
    @ObservationIgnored private let api: ChannelAPI

    init(api: ChannelAPI) {
        self.api = api
    }

    /// A picture fitted to `box` cells of `cell` pixels, or nil while it loads or if it can't.
    func picture(_ attachment: ChannelAttachment, box: Size, cell: Size) -> Picture? {
        _ = arrivals
        guard let identity = ChannelAttachmentCache.identity(for: attachment, api: api) else { return nil }
        let key = Key(identity: identity, box: box, cell: cell)
        if let picture = made[key] { return picture }
        if let data = attachment.base64.flatMap({ Data(base64Encoded: $0) }) {
            let picture = Self.image(ChannelImageDecoder.thumbnail(data: data, maxPixelSize: Self.longest(box, cell)),
                                     box: box, cell: cell).map { Picture(image: $0, bytes: data.count) }
            made[key] = picture
            return picture
        }
        if started.insert(key).inserted {
            let api = api
            Task { [weak self] in
                guard let file = try? await ChannelAttachmentCache.shared.file(for: attachment, api: api),
                      let image = await Self.image(file, box: box, cell: cell) else { return }
                let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
                self?.made[key] = Picture(image: image, bytes: bytes)
                self?.arrivals += 1
            }
        }
        return nil
    }

    /// The file behind a picture or any other attachment, loading it if it isn't yet, under the attachment's own name.
    func file(_ attachment: ChannelAttachment) async -> URL? {
        guard let file = try? await ChannelAttachmentCache.shared.file(for: attachment, api: api) else { return nil }
        return (try? ChannelAttachmentCache.export(file, named: attachment.displayName)) ?? file
    }

    private nonisolated static func longest(_ box: Size, _ cell: Size) -> Int {
        max(box.columns * cell.columns, box.rows * cell.rows)
    }

    @concurrent
    private static func image(_ file: URL, box: Size, cell: Size) async -> TerminalImage? {
        image(ChannelImageDecoder.thumbnail(file: file, maxPixelSize: longest(box, cell))?.image, box: box, cell: cell)
    }

    /// The picture scaled to keep its shape inside `box`, never past its own size, centered on transparent pixels
    /// that fill whole cells, and written as a PNG.
    private nonisolated static func image(_ source: CGImage?, box: Size, cell: Size) -> TerminalImage? {
        guard let source else { return nil }
        let width = Double(source.width), height = Double(source.height)
        guard width > 0, height > 0 else { return nil }
        let scale = min(Double(box.columns * cell.columns) / width, Double(box.rows * cell.rows) / height, 1)
        let size = Size(columns: max(1, Int((width * scale / Double(cell.columns)).rounded(.up))),
                        rows: max(1, Int((height * scale / Double(cell.rows)).rounded(.up))))
        let pixels = (width: size.columns * cell.columns, height: size.rows * cell.rows)
        guard let context = CGContext(data: nil, width: pixels.width, height: pixels.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        let drawn = (width: width * scale, height: height * scale)
        context.draw(source, in: CGRect(x: (Double(pixels.width) - drawn.width) / 2,
                                        y: (Double(pixels.height) - drawn.height) / 2,
                                        width: drawn.width, height: drawn.height))
        guard let image = context.makeImage() else { return nil }
        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return TerminalImage(png: [UInt8](png as Data), size: size)
    }
}
