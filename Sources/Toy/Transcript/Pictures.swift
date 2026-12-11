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
    struct Key: Hashable {
        let identity: String
        /// The most cells it may fill.
        let box: Size
        /// A cell's size in pixels.
        let cell: Size
        /// Whether it grows past its own pixels to fill the box.
        let fills: Bool
    }

    /// Moves each time a picture that loaded in the background is ready, which is all a view observes of them.
    private(set) var arrivals = 0
    /// The pictures still loading that have taken long enough to say so.
    private(set) var slow: Set<Key> = []
    @ObservationIgnored private var made: [Key: TerminalImage?] = [:]
    @ObservationIgnored private var started: Set<Key> = []
    @ObservationIgnored private let api: ChannelAPI

    init(api: ChannelAPI) {
        self.api = api
    }

    /// A picture fitted to `box` cells of `cell` pixels, or nil while it loads or if it can't. With `fills`, it grows
    /// past its own pixels to fill the box, as half blocks do in the viewer.
    func picture(_ attachment: ChannelAttachment, box: Size, cell: Size, fills: Bool = false) -> TerminalImage? {
        _ = arrivals
        guard let identity = ChannelAttachmentCache.identity(for: attachment, api: api) else { return nil }
        let key = Key(identity: identity, box: box, cell: cell, fills: fills)
        if let picture = made[key] { return picture }
        let stated = Self.stated(attachment)
        if let data = attachment.base64.flatMap({ Data(base64Encoded: $0) }) {
            let picture = Self.image(ChannelImageDecoder.thumbnail(data: data, maxPixelSize: Self.longest(box, cell)),
                                     box: box, cell: cell, fills: fills, stated: stated)
            made[key] = picture
            return picture
        }
        if started.insert(key).inserted {
            let api = api
            Task { [weak self] in
                guard let file = try? await ChannelAttachmentCache.shared.file(for: attachment, api: api),
                      let image = await Decoder.shared.image(file, box: box, cell: cell, fills: fills, stated: stated)
                else { return }
                self?.made[key] = image
                self?.slow.remove(key)
                self?.arrivals += 1
            }
        }
        return nil
    }

    /// Whether a picture fitted to `box` cells of `cell` pixels has taken long enough to load to say so.
    func isSlow(_ attachment: ChannelAttachment, box: Size, cell: Size) -> Bool {
        key(attachment, box: box, cell: cell).map(slow.contains) ?? false
    }

    /// Notes that a picture fitted to `box` cells of `cell` pixels has taken long enough to load to say so, unless
    /// it's in.
    func markSlow(_ attachment: ChannelAttachment, box: Size, cell: Size) {
        guard let key = key(attachment, box: box, cell: cell), made[key] == nil else { return }
        slow.insert(key)
    }

    private func key(_ attachment: ChannelAttachment, box: Size, cell: Size) -> Key? {
        ChannelAttachmentCache.identity(for: attachment, api: api).map { Key(identity: $0, box: box, cell: cell, fills: false) }
    }

    /// The cells a picture will take in `box` cells of `cell` pixels, from the size the server states for it, so it can
    /// hold its place while it loads, or nil where the server doesn't say.
    func size(of attachment: ChannelAttachment, box: Size, cell: Size, fills: Bool = false) -> Size? {
        Self.stated(attachment).flatMap { Self.fit($0, box: box, cell: cell, fills: fills)?.size }
    }

    /// The width and height in pixels the server states for a picture, turned as it's shown.
    private static func stated(_ attachment: ChannelAttachment) -> (width: Double, height: Double)? {
        guard let width = attachment.width, let height = attachment.height else { return nil }
        return (Double(width), Double(height))
    }

    /// The file behind a picture or any other attachment, loading it if it isn't yet, under the attachment's own name.
    func file(_ attachment: ChannelAttachment) async -> URL? {
        guard let file = try? await ChannelAttachmentCache.shared.file(for: attachment, api: api) else { return nil }
        return (try? ChannelAttachmentCache.export(file, named: attachment.displayName)) ?? file
    }

    fileprivate nonisolated static func longest(_ box: Size, _ cell: Size) -> Int {
        max(box.columns * cell.columns, box.rows * cell.rows)
    }

    /// Decodes pictures one at a time, for every channel, off the main actor. A channel opened on many pictures would
    /// otherwise decode them all at once, each on a thread of its own with buffers of its own, which the allocator
    /// keeps once they're freed.
    actor Decoder {
        static let shared = Decoder()

        /// The picture in `file` fitted to `box` cells of `cell` pixels, as `Pictures.image` fits it.
        func image(_ file: URL, box: Size, cell: Size, fills: Bool,
                   stated: (width: Double, height: Double)?) -> TerminalImage? {
            Pictures.image(ChannelImageDecoder.thumbnail(file: file, maxPixelSize: Pictures.longest(box, cell))?.image,
                           box: box, cell: cell, fills: fills, stated: stated)
        }
    }

    /// The picture scaled to keep its shape inside `box`, never past its own size unless it `fills` the box, centered
    /// on transparent pixels that fill whole cells, and written as a PNG. With the size the server `stated`, it takes
    /// the cells that size does, whatever size it decoded at, so nothing moves as it arrives.
    nonisolated static func image(_ source: CGImage?, box: Size, cell: Size, fills: Bool = false,
                                  stated: (width: Double, height: Double)? = nil) -> TerminalImage? {
        guard let source else { return nil }
        let own = (width: Double(source.width), height: Double(source.height))
        guard own.width > 0, own.height > 0,
              let fit = fit(stated ?? own, box: box, cell: cell, fills: fills) else { return nil }
        let pixels = (width: fit.size.columns * cell.columns, height: fit.size.rows * cell.rows)
        guard let context = CGContext(data: nil, width: pixels.width, height: pixels.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        var drawn = fit.drawn
        // A picture whose shape isn't the one stated keeps its own, inside the room the stated one took.
        if stated != nil {
            let scale = min(drawn.width / own.width, drawn.height / own.height)
            drawn = (own.width * scale, own.height * scale)
        }
        context.draw(source, in: CGRect(x: (Double(pixels.width) - drawn.width) / 2,
                                        y: (Double(pixels.height) - drawn.height) / 2,
                                        width: drawn.width, height: drawn.height))
        return TerminalImage(context, size: fit.size)
    }

    /// The cells a picture `pixels` big takes in `box` cells of `cell` pixels, scaled to keep its shape and never past
    /// its own size unless it `fills` the box, and the pixels it's drawn at.
    nonisolated static func fit(_ pixels: (width: Double, height: Double), box: Size, cell: Size,
                                fills: Bool = false) -> (size: Size, drawn: (width: Double, height: Double))? {
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        let scale = min(Double(box.columns * cell.columns) / pixels.width, Double(box.rows * cell.rows) / pixels.height,
                        fills ? .infinity : 1)
        let drawn = (width: pixels.width * scale, height: pixels.height * scale)
        return (Size(columns: max(1, Int((drawn.width / Double(cell.columns)).rounded(.up))),
                     rows: max(1, Int((drawn.height / Double(cell.rows)).rounded(.up)))), drawn)
    }
}

extension ChannelAttachment {
    /// Whether it's a picture, as `isImage` says, worked out once for each kind of file, since its content type is
    /// looked up in LaunchServices, which copies its database each time.
    var isPicture: Bool { Kind.of(self).isImage }

    /// Its kind in words, as "PDF document", worked out once for each kind of file.
    var kindDescription: String? { Kind.of(self).description }

    /// What a kind of file is, by its MIME type and its name's extension, which are all its content type is made from.
    private struct Kind {
        let isImage: Bool
        let description: String?

        private static var known: [String: Kind] = [:]

        static func of(_ attachment: ChannelAttachment) -> Kind {
            let key = (attachment.mimeType ?? "") + "|" + (attachment.displayName as NSString).pathExtension
            if let kind = known[key] { return kind }
            let kind = Kind(isImage: attachment.isImage, description: attachment.contentType?.localizedDescription)
            known[key] = kind
            return kind
        }
    }
}
