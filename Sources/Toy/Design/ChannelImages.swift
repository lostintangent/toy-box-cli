import CoreGraphics
import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

/// Channels' uploaded images, each fetched once through ToyBoxClient's `ChannelAvatarImages`, with the average color
/// a tile takes where images don't draw.
@Observable
final class ChannelImages {
    static let shared = ChannelImages()

    /// An image ready to draw, its average color, and the white or black that reads on that color.
    struct Loaded {
        let image: CGImage
        let fill: Color
        let ink: Color
    }

    /// Moves each time an image is in, which is all a view observes of them.
    private(set) var arrivals = 0
    @ObservationIgnored private var loaded: [URL: Loaded] = [:]
    @ObservationIgnored private var started: Set<URL> = []

    /// The channel's image, or nil while it loads or when it can't. A server that refuses it, or an image that can't
    /// be decoded, isn't asked again, and a connection that failed is tried again the next time the tile draws.
    func image(_ picture: Tile.Picture) -> Loaded? {
        _ = arrivals
        guard let url = picture.api.resourceURL(picture.address) else { return nil }
        if let image = loaded[url] { return image }
        guard started.insert(url).inserted else { return nil }
        Task { [weak self] in
            let images = ChannelAvatarImages.shared
            guard case .loaded(let image) = await images.load(picture.address, api: picture.api) else {
                if images.image(picture.address, api: picture.api) == nil { self?.started.remove(url) }
                return
            }
            guard let self else { return }
            let fill = Self.average(of: image) ?? Tile.channelFill
            // White or black, whichever reads better on it, by the rule a mark's ink follows.
            let ink = AgentAvatar(mark: "", color: fill).resolvedInk.flatMap(Color.init(hex:)) ?? .rgb(255, 255, 255)
            loaded[url] = Loaded(image: image, fill: Color(hex: fill) ?? .rgb(8, 145, 178), ink: ink)
            arrivals += 1
        }
        return nil
    }

    /// The image's average color as `#` and six hex digits, from its opaque parts, worked out by drawing it 16 pixels
    /// on a side.
    private static func average(of image: CGImage) -> String? {
        let side = 16
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var (red, green, blue, alpha) = (0, 0, 0, 0)
        for pixel in 0..<(side * side) {
            // Premultiplied, so each pixel counts as much as it covers.
            red += Int(pixels[pixel * 4]); green += Int(pixels[pixel * 4 + 1]); blue += Int(pixels[pixel * 4 + 2])
            alpha += Int(pixels[pixel * 4 + 3])
        }
        guard alpha > 0 else { return nil }
        func level(_ sum: Int) -> Int { min(255, sum * 255 / alpha) }
        return String(format: "#%02x%02x%02x", level(red), level(green), level(blue))
    }
}
