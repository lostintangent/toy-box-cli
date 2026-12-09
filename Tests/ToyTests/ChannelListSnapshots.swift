import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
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
        let host = TestHost(size: size, colorScheme: colorScheme, capabilities: Self.capabilities(colorScheme)) { app.body }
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
        let host = TestHost(size: Size(columns: 58, rows: 24), capabilities: Self.capabilities(.dark)) { app.body }
        #expect(!host.screen.contains("▀"))
        host.advance(by: .milliseconds(300))
        try expectSnapshot(host.svg(), named: "channel-list-58-dark-loading")
    }

    @Test func enterOpensTheFirstChannelTheFilterKeepsAndEndsTheFilter() async throws {
        let app = try await Studio.app()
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

    @Test func reducedMotionHoldsTheSpinnersStill() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 30), reduceMotion: true) { app.body }
        #expect(host.screen.contains("⋯"))
        #expect(!host.screen.contains("⠋"))
    }

    /// Ghostty's default dark, or Terminal.app's light, in truecolor.
    static func capabilities(_ colorScheme: ColorScheme) -> Capabilities {
        let (background, foreground): (UInt32, UInt32) = colorScheme == .dark ? (0x282C34, 0xFFFFFF) : (0xFFFFFF, 0x000000)
        return Capabilities(colorDepth: .truecolor, foreground: Color(hex: foreground), background: Color(hex: background),
                            colorScheme: colorScheme)
    }
}

extension ChannelListSnapshots {
    /// Where the terminal draws Unicode placeholders, channels and agents show their real avatars, as images in the
    /// tiles' columns.
    @Test func avatarsDrawAsImagesWherePlaceholdersDo() async throws {
        let app = try await Studio.app()
        let capabilities = Capabilities(kittyGraphics: true, colorDepth: .truecolor, foreground: Color(hex: 0xFFFFFF),
                                        background: Color(hex: 0x282C34), colorScheme: .dark,
                                        cellPixels: Size(columns: 8, rows: 17))
        let images = TestHost(size: Size(columns: 140, rows: 30), capabilities: capabilities) { app.body }
        let tiles = TestHost(size: Size(columns: 140, rows: 30), capabilities: Self.capabilities(.dark)) { app.body }
        // A placeholder cell is U+10EEEE with diacritics after it, which a character holds as one.
        #expect(images.screen.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!tiles.screen.unicodeScalars.contains("\u{10EEEE}"))
        #expect(!images.screen.contains("▐L▌"))
    }
}
