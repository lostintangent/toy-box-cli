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
        let host = TestHost(size: Size(columns: 58, rows: 24), playing: .dark, reduceMotion: false) { app.body }
        #expect(!host.screen.contains("▀"))
        host.advance(by: .milliseconds(300))
        try expectSnapshot(host.svg(), named: "channel-list-58-dark-loading")
    }

    @Test func enterOpensTheFirstChannelTheFilterKeepsAndEndsTheFilter() async throws {
        let app = try await Studio.app()
        app.drawer = .channelList
        let host = TestHost(size: Size(columns: 96, rows: 30), reduceMotion: true) { app.body }
        host.press(Key("/"))
        host.type("holi")
        #expect(host.screen.contains("Holiday season"))
        #expect(!host.screen.contains("Recipe box"))
        host.press(Key(.enter))
        #expect(app.openChannel?.channelID == "holiday-season")
        #expect(app.channelList.filter == nil)
        // The drawer comes back with every channel.
        host.press(Key("b", .control))
        #expect(host.screen.contains("Recipe box"))
    }

    /// Where it docks, ⌃B only hides the list and shows it again, leaving the keyboard where it was, and hiding it while
    /// it has the keyboard gives the keyboard to the composer. Where the list is a drawer, ⌃B slides it out with the
    /// keyboard and back again.
    @Test func controlBOnlyShowsAndHidesTheList() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 200, rows: 30), reduceMotion: true) { app.body }
        app.focus.current = .composer
        host.press(Key("b", .control))
        #expect(app.focus.current == .composer)
        #expect(!host.screen.contains("Recipe box"))
        host.press(Key("b", .control))
        #expect(app.focus.current == .composer)
        #expect(host.screen.contains("Recipe box"))
        app.focus.current = .channelList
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

    /// ← and → move the keyboard between the list, the messages and the overview: back to the message you were last
    /// on, the open channel in the list, and the overview's row. A pane you've hidden stays out of reach, a drawer
    /// slides in toward the arrow and out again, and an open menu keeps the arrows.
    @Test func theArrowsMoveBetweenThePanes() async throws {
        let app = try await Studio.busyApp()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 200, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .composer
        host.press(.escape)
        host.press(Key("k"))
        let message = transcript.selected
        #expect(host.press(Key(.right)))
        #expect(app.focus.current == .overview)
        #expect(transcript.selected == nil)
        #expect(!host.press(Key(.right)))
        host.press(Key("h"))
        #expect(app.focus.current == .transcript)
        #expect(transcript.selected == message)
        host.press(Key(.left))
        #expect(app.focus.current == .channelList)
        #expect(app.channelList.cursor == app.openChannel.map { .channel($0) })
        #expect(!host.press(Key(.left)))
        host.press(Key("l"))
        #expect(transcript.selected == message)

        host.press(Key("b", .control))
        #expect(!host.press(Key(.left)))
        #expect(host.statusBar.contains("→ panes"))
        host.press(Key(.enter))
        // An open menu's bar says only how to choose and close.
        #expect(host.statusBar.contains("↑↓ choose   ⎋ close"))
        host.press(Key(.right))
        #expect(app.focus.current == .transcript)
        host.press(.escape)

        host.resize(to: Size(columns: 96, rows: 40))
        host.press(Key(.left))
        #expect(app.drawer == .channelList)
        #expect(app.focus.current == .channelList)
        host.press(Key(.right))
        #expect(app.drawer == nil)
        host.press(Key(.right))
        #expect(app.drawer == .overview)
        #expect(app.focus.current == .overview)
    }

    /// From an empty composer, ← and → go to the list and the overview, as they do from the messages, and the bar names
    /// them. With a draft they move its caret, and `h` and `l` stay letters.
    @Test func theArrowsLeaveAnEmptyComposer() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .composer
        // With nothing typed, the bar names the arrows in the new line's place.
        #expect(host.statusBar.contains("←→ panes"))
        host.press(Key(.left))
        #expect(app.focus.current == .channelList)
        app.focus.current = .composer
        host.press(Key(.right))
        #expect(app.focus.current == .overview)
        app.focus.current = .composer
        host.type("hl")
        host.press(Key(.left))
        #expect(app.focus.current == .composer)
        #expect(app.composer?.draft.text == "hl")
        #expect(host.statusBar.contains("⇧⏎ new line"))
    }

    /// The palette slides the list's drawer in before it opens over the frame, so nothing sits under it, and
    /// closing it gives the keyboard to the composer, as sliding the drawer in did.
    @Test func thePaletteTakesTheKeyboardFromTheDrawerAndGivesItBack() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 30), reduceMotion: true) { app.body }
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
}

extension ChannelListSnapshots {
    /// Where the terminal draws Unicode placeholders, channels and agents show their real avatars, as images in the
    /// tiles' columns, and a pin and a folder are images too, a folder's in place of the `/` after its name.
    @Test func avatarsDrawAsImagesWherePlaceholdersDo() async throws {
        let app = try await Studio.app()
        let images = TestHost(size: Size(columns: 140, rows: 30), playing: .dark,
                              capabilities: Capabilities(kittyGraphics: true, colorDepth: .truecolor)) { app.body }
        let tiles = TestHost(size: Size(columns: 140, rows: 30), playing: .dark) { app.body }
        // A placeholder cell is U+10EEEE with diacritics after it, which a character holds as one.
        #expect(images.screen.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!tiles.screen.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!images.screen.contains("▐L▌"))
        #expect(!images.screen.contains(Glyphs.pin))
        #expect(tiles.screen.contains(Glyphs.pin))
        let folder = try #require(images.point(of: " recipe-box"))
        let row = images.screen.split(separator: "\n", omittingEmptySubsequences: false)[folder.row]
        #expect(row.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!images.screen.contains("recipe-box/"))
        #expect(tiles.screen.contains("recipe-box/"))
    }

    /// A channel whose avatar is an uploaded image draws the image where placeholders draw, in the list and the
    /// palette. Everywhere else its tile takes the image's average color, with its initial on it, in place of the cyan
    /// it shows while the image loads.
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
        // The palette draws the avatar the list does.
        images.press(Key("k", .control))
        images.type("recipe")
        #expect(images.screen.contains("Recipe box"))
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
