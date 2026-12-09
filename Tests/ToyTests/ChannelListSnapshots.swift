import CoreGraphics
import Foundation
import ImageIO
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import UniformTypeIdentifiers
@testable import Toy

/// The channel list in its frame, at the four widths, in dark and light, against design.md's pictures. Each
/// snapshot is an SVG of the cells in their colors, which a person can open to sign it off. With
/// `TOY_RECORD_SNAPSHOTS` set, the tests write the snapshots instead of checking them.
@Suite(.timeLimit(.minutes(1)))
struct ChannelListSnapshots {
    nonisolated static let sizes = [Size(columns: 200, rows: 30), Size(columns: 140, rows: 30), Size(columns: 96, rows: 30),
                        Size(columns: 58, rows: 24)]

    @Test(arguments: sizes, [ColorScheme.dark, .light])
    func theListInItsFrame(size: Size, colorScheme: ColorScheme) async throws {
        let app = try await Studio.app()
        app.drawer = .channelList
        let host = TestHost(size: size, playing: colorScheme) { app.body }
        try expectSnapshot(host.svg(), named: "channel-list-\(size.columns)-\(colorScheme)")
    }

    /// A drawer at 58 columns while mac-mini's first load runs: nothing under it for 300 ms, then its placeholders.
    @Test func aFirstLoadShowsPlaceholdersAfterAMoment() async throws {
        let mini = FakeServer.host(FakeServer.server(named: "mac-mini"), catalog: nil)
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio", peers: [mini]), catalog: Studio.studio)
        let app = try ToyApp.scratch(studio, now: Studio.now)
        let servers = app.servers
        for await isShown in Observations({ servers.shown.count == 2 && servers.shown.first?.connection == .connected })
        where isShown { break }
        app.open(try #require(app.servers.catalogs.first?.target("launch-site")))
        app.drawer = .channelList
        let host = TestHost(size: Size(columns: 58, rows: 24), playing: .dark) { app.body }
        #expect(!host.screen.contains("▀"))
        host.advance(by: .milliseconds(300))
        try expectSnapshot(host.svg(), named: "channel-list-58-dark-loading")
    }

    @Test func enterOpensTheFirstChannelTheFilterKeepsAndEndsTheFilter() async throws {
        let app = try await Studio.app()
        app.drawer = .channelList
        let host = TestHost(size: Size(columns: 96, rows: 30)) { app.body }
        host.press(Key("/"))
        host.type("holi")
        #expect(host.screen.contains("Holiday season"))
        #expect(!host.screen.contains("Recipe box"))
        host.press(Key(.enter))
        #expect(app.openChannel?.channelID == "holiday-season")
        #expect(app.channelList.filter == nil)
        #expect(host.screen.contains("Recipe box"))
    }

    /// ⌃B from the composer gives a docked list the keyboard, and a second ⌃B hides it and gives the keyboard back.
    /// Where the list is a drawer, ⌃B slides it out with the keyboard and back again.
    @Test func controlBFocusesTheListThenHidesIt() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 200, rows: 30)) { app.body }
        app.focus.current = .composer
        host.press(Key("b", .control))
        #expect(app.focus.current == .channelList)
        #expect(host.screen.contains("Recipe box"))
        host.press(Key("b", .control))
        #expect(app.focus.current == .composer)
        #expect(!host.screen.contains("Recipe box"))
        host.resize(to: Size(columns: 96, rows: 30))
        host.press(Key("b", .control))
        #expect(app.drawer == .channelList)
        #expect(app.focus.current == .channelList)
        host.press(Key("b", .control))
        #expect(app.drawer != .channelList)
        #expect(app.focus.current == .composer)
    }

    /// The palette slides the list's drawer in before it opens over the frame, so nothing sits under it, and
    /// closing it gives the keyboard to the composer, as sliding the drawer in did.
    @Test func thePaletteTakesTheKeyboardFromTheDrawerAndGivesItBack() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 30)) { app.body }
        app.focus.current = .composer
        host.press(Key("b", .control))
        #expect(app.drawer == .channelList)
        host.press(Key("k", .control))
        #expect(app.drawer == nil)
        #expect(app.focus.current == .palette)
        host.press(.escape)
        #expect(app.focus.current == .composer)
        #expect(app.drawer == nil)
    }

    @Test func reducedMotionHoldsTheSpinnersStill() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 30), reduceMotion: true) { app.body }
        #expect(host.screen.contains("⋯"))
        #expect(!host.screen.contains("⠋"))
    }

}

extension TestHost {
    /// A host for Ghostty's default dark, or Terminal.app's light, in truecolor.
    convenience init<Content: View>(size: Size, playing colorScheme: ColorScheme,
                                    capabilities: Capabilities = Capabilities(colorDepth: .truecolor),
                                    @ViewBuilder content: @escaping @MainActor () -> Content) {
        let (background, foreground): (UInt32, UInt32) = colorScheme == .dark ? (0x282C34, 0xFFFFFF) : (0xFFFFFF, 0x000000)
        self.init(size: size, colorScheme: colorScheme, foreground: Color(hex: foreground),
                  background: Color(hex: background), capabilities: capabilities, content: content)
    }
}

extension ChannelListSnapshots {
    /// Where the terminal draws Unicode placeholders, channels and agents show their real avatars, as images in the
    /// tiles' columns.
    @Test func avatarsDrawAsImagesWherePlaceholdersDo() async throws {
        let app = try await Studio.app()
        let images = TestHost(size: Size(columns: 140, rows: 30), playing: .dark,
                              capabilities: Capabilities(kittyGraphics: true, colorDepth: .truecolor)) { app.body }
        let tiles = TestHost(size: Size(columns: 140, rows: 30), playing: .dark) { app.body }
        // A placeholder cell is U+10EEEE with diacritics after it, which a character holds as one.
        #expect(images.screen.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!tiles.screen.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!images.screen.contains("▐L▌"))
    }

    /// A channel whose avatar is an uploaded image draws the image where placeholders draw. Everywhere else its tile
    /// takes the image's average color, with its initial on it, in place of the cyan it shows while the image loads.
    @Test func aChannelsImageIsItsAvatarOrItsTilesColor() async throws {
        var catalog = Studio.studio
        let index = try #require(catalog.channels.firstIndex { $0.id == "recipe-box" })
        catalog.channels[index].avatar = .image("/avatars/recipe-box.png")
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: catalog,
                                     files: ["/avatars/recipe-box.png": Self.png(of: 0x7C3AED)])
        let app = try ToyApp.scratch(studio, now: Studio.now)
        let servers = app.servers
        for await isLive in Observations({ servers.shown.first?.connection == .connected }) where isLive { break }
        let images = TestHost(size: Size(columns: 140, rows: 30), playing: .dark,
                              capabilities: Capabilities(kittyGraphics: true, colorDepth: .truecolor)) { app.body }
        let tiles = TestHost(size: Size(columns: 140, rows: 30), playing: .dark) { app.body }
        #expect(tiles.svg().contains("#0891b2"))
        let api = try #require(servers.catalogs.first).api
        let picture = try #require(Tile.Picture(catalog.channels[index], api: api))
        for await isIn in Observations({ ChannelImages.shared.image(picture) != nil }) where isIn { break }
        #expect(tiles.screen.contains("▐R▌"))
        #expect(tiles.svg().contains("#7c3aed"))
        #expect(!tiles.svg().contains("#0891b2"))
        #expect(!images.screen.contains("▐R▌"))
    }

    /// A PNG of one color.
    private static func png(of hex: UInt32) -> Data {
        let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                             blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let png = NSMutableData()
        let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return png as Data
    }
}
