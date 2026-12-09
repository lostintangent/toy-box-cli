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

/// Images `toy` made for the terminal, by what they were made from. Each is kept while it's among the most recently
/// asked for, or while anything else still holds it, as the views on screen hold theirs. So nothing on screen is made
/// again, and one that nothing shows any more, such as an avatar faded for a drawer long closed or a stack of faces
/// nobody's working in, lets go of its bytes.
final class ImageCache<Key: Hashable> {
    private var recent: [Key: (image: TerminalImage?, use: Int)] = [:]
    private var held: [Key: Held] = [:]
    private var uses = 0
    /// How many of the most recently used it keeps however few hold them.
    private let keeps: Int

    private struct Held {
        weak var image: TerminalImage?
    }

    init(keeping keeps: Int) {
        self.keeps = keeps
    }

    /// The image for `key`, made by `make` unless it's kept or still held.
    func image(_ key: Key, make: () -> TerminalImage?) -> TerminalImage? {
        uses += 1
        if let entry = recent[key] {
            recent[key]?.use = uses
            return entry.image
        }
        let image = held[key]?.image ?? make()
        recent[key] = (image, uses)
        if let image { held[key] = Held(image: image) }
        if recent.count > 2 * keeps { forget() }
        return image
    }

    /// Lets go of all but the most recently used, and of what nothing holds any more.
    private func forget() {
        let kept = recent.sorted { $0.value.use > $1.value.use }.prefix(keeps)
        recent = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        held = held.filter { $0.value.image != nil }
    }
}
