import AppKit

/// This Mac's clipboard, which `toy` reads a picture from when it runs on the Mac you're at.
enum Clipboard {
    /// The picture on the clipboard as PNG, or nil when there's none.
    static func image() -> Data? {
        let pasteboard = NSPasteboard.general
        if let png = pasteboard.data(forType: .png) { return png }
        guard let tiff = pasteboard.data(forType: .tiff), let image = NSBitmapImageRep(data: tiff) else { return nil }
        return image.representation(using: .png, properties: [:])
    }
}
