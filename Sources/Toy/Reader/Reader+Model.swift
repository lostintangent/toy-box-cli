import CoreGraphics
import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Reader {
    /// The artifact open in the reader, which ToyBoxClient's artifact session loads as the Apple apps' viewers do,
    /// where it's scrolled, its picture made for the terminal's cells, and what had the keyboard before it, which Esc
    /// gives back.
    @Observable
    final class Model {
        let session: ChannelArtifactSession
        @ObservationIgnored let scroll = ScrollPosition()
        /// The open picture as cells, for the box and cell size it was made for.
        private var picture: (key: PictureKey, image: TerminalImage)?
        @ObservationIgnored private var making: PictureKey?
        @ObservationIgnored private var focusBefore: ToyApp.Focused?
        /// Opens an address or a file in its own app, as a click on the reader's link does, which tests watch instead.
        @ObservationIgnored var opens: @MainActor (URL) -> Void = Model.open

        /// Loads artifacts through `urlSession`, the one `toy` reaches its servers through.
        init(urlSession: URLSession) {
            session = ChannelArtifactSession(decodeImage: Reader.decode,
                                             download: { try await Reader.download($0, from: $1, with: urlSession) })
        }

        private struct PictureKey: Equatable {
            let artifact: String
            let box: Size
            let cell: Size
        }

        /// Opens an artifact of the channel `store` holds in the transcript's place, and gives the reader the keyboard.
        func open(_ artifact: ChannelArtifact, in store: ChannelStore, app: ToyApp) {
            session.configure(api: store.api, channelID: store.id, artifacts: store.artifacts)
            session.open(artifact)
            scroll.scrollTo(edge: .top)
            if app.focus.current != .reader { focusBefore = app.focus.current }
            app.focus.current = .reader
        }

        /// Puts the transcript back as it was, and gives the keyboard back to what had it.
        func close(app: ToyApp) {
            guard session.isPresented else { return }
            session.close()
            picture = nil
            if app.focus.current == .reader {
                app.focus.current = focusBefore ?? .transcript
                if app.focus.current == .transcript { app.transcript?.browse() }
            }
            focusBefore = nil
        }

        /// Whether the open artifact is one `toy` doesn't draw, which opens in another app instead.
        var opensElsewhere: Bool { session.isPresented && ![.markdown, .image].contains(session.kind) }

        /// ↑↓ or j and k scroll a line, Space and the page keys a page, `o` opens what `toy` doesn't draw, r tries a
        /// failed load again, and Esc goes back.
        func press(_ key: Key, page: Int, app: ToyApp) -> KeyPress.Result {
            switch key {
            case Key("o") where opensElsewhere: openElsewhere()
            case Key(.down), Key("j"): scroll.scroll(by: 1)
            case Key(.up), Key("k"): scroll.scroll(by: -1)
            case Key(.pageDown), Key(" "): scroll.scroll(by: page)
            case Key(.pageUp): scroll.scroll(by: -page)
            case Key("r") where session.loadError != nil: session.reload()
            case Key(.escape): close(app: app)
            default: return .ignored
            }
            return .handled
        }

        /// Opens SVG and HTML at their address in the browser, and any other file in its own app once it's here.
        private func openElsewhere() {
            let file = [.svg, .html].contains(session.kind) ? nil : session.content?.file
            guard let target = file ?? session.resource else { return }
            opens(target)
        }

        private static func open(_ target: URL) {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/open")
            process.arguments = [target.isFileURL ? target.path : target.absoluteString]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }

        /// The open picture fitted to `box` cells of `cell` pixels, or nil while it's made.
        func picture(_ decoded: ArtifactDecodedImage, box: Size, cell: Size) -> TerminalImage? {
            guard let artifact = session.artifact?.id else { return nil }
            let key = PictureKey(artifact: artifact, box: box, cell: cell)
            if let picture, picture.key == key { return picture.image }
            guard making != key else { return nil }
            making = key
            let image = decoded.image
            Task { [weak self] in
                let made = await Self.make(image, box: box, cell: cell)
                guard let self, making == key, let made else { return }
                picture = (key, made)
            }
            return nil
        }

        @concurrent
        private static func make(_ image: CGImage, box: Size, cell: Size) async -> TerminalImage? {
            Pictures.image(image, box: box, cell: cell)
        }
    }

    /// Fetches an artifact's file from its server as ToyBoxClient's `ArtifactDownload` does, through `toy`'s own URL
    /// session, to a folder of its own under its own name.
    @concurrent
    static func download(_ artifact: ChannelArtifact, from resource: URL, with session: URLSession) async throws -> URL {
        let request = URLRequest(url: resource, cachePolicy: .reloadIgnoringLocalCacheData)
        let (temporary, response) = try await session.download(for: request)
        guard let http = response as? HTTPURLResponse else { throw ChannelAPIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw ChannelAPIError.http(status: http.statusCode, message: nil) }
        let folder = URL.temporaryDirectory.appending(path: "toy-artifacts/\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = (artifact.file.path as NSString).lastPathComponent
        let file = folder.appending(path: ["", ".", "..", "/"].contains(name) ? "Artifact" : name)
        try FileManager.default.moveItem(at: temporary, to: file)
        return file
    }

    /// Decodes a picture artifact with ImageIO, as the Apple apps' decoders do. `toy` opens SVG in the browser, so it
    /// never decodes one.
    @concurrent
    static func decode(_ file: URL, kind: ArtifactContentKind, maximumPixelSize: Int?) async throws -> ArtifactDecodedImage {
        guard kind == .image, let decoded = ChannelImageDecoder.thumbnail(file: file, maxPixelSize: maximumPixelSize ?? 4096)
        else { throw ChannelAttachmentError.invalidImage }
        return decoded
    }
}
