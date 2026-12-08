import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
@testable import Toy

/// The channel list in its frame, at the four widths, in dark and light, against design.md's pictures. Each
/// snapshot is an SVG of the cells in their colors, which a person can open to sign it off. With
/// `TOY_RECORD_SNAPSHOTS` set, the tests write the snapshots instead of checking them.
struct ChannelListSnapshots {
    nonisolated static let sizes = [Size(columns: 200, rows: 30), Size(columns: 140, rows: 30), Size(columns: 96, rows: 30),
                        Size(columns: 58, rows: 24)]

    /// mac-studio with its peer mac-mini, live, with Launch site open and the list's cursor on Trip to Lisbon. Times
    /// read in Cupertino's time zone wherever the tests run.
    private func studio() async throws -> ToyApp {
        NSTimeZone.default = Studio.timeZone
        let mini = FakeServer.host(FakeServer.server(named: "mac-mini"), catalog: Studio.mini)
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio", peers: [mini]), catalog: Studio.studio,
                                     channels: [Studio.launchSite])
        let app = try ToyApp.scratch(studio, now: Studio.now)
        let servers = app.servers
        for await isLive in Observations({ servers.shown.count == 2 && servers.shown.allSatisfy { $0.connection == .connected } })
        where isLive { break }
        let launchSite = try #require(app.servers.catalogs.first?.target("launch-site"))
        app.open(launchSite)
        let transcript = try #require(app.transcript)
        for await isBuilt in Observations({ transcript.store.phase.isConnected && !transcript.rows.isEmpty }) where isBuilt { break }
        app.channelList.show(try #require(app.servers.catalogs.first?.target("trip-to-lisbon")))
        return app
    }

    @Test(arguments: sizes, [ColorScheme.dark, .light])
    func theListInItsFrame(size: Size, colorScheme: ColorScheme) async throws {
        let app = try await studio()
        let host = TestHost(size: size, colorScheme: colorScheme, capabilities: Self.capabilities(colorScheme)) { app.body }
        try expectSnapshot(host.svg(), named: "channel-list-\(size.columns)-\(colorScheme)")
    }

    /// A drawer at 58 columns while mac-mini's first load runs: nothing under it for 300 ms, then its placeholders.
    @Test func aFirstLoadShowsPlaceholdersAfterAMoment() async throws {
        NSTimeZone.default = Studio.timeZone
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
        let app = try await studio()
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
        let app = try await studio()
        let host = TestHost(size: Size(columns: 96, rows: 30), reduceMotion: true) { app.body }
        #expect(host.screen.contains("⋯"))
        #expect(!host.screen.contains("⠋"))
    }

    /// Ghostty's default dark, or Terminal.app's light, in truecolor.
    private static func capabilities(_ colorScheme: ColorScheme) -> Capabilities {
        let (background, foreground): (UInt32, UInt32) = colorScheme == .dark ? (0x282C34, 0xFFFFFF) : (0xFFFFFF, 0x000000)
        return Capabilities(colorDepth: .truecolor, foreground: Color(hex: foreground), background: Color(hex: background),
                            colorScheme: colorScheme)
    }

    private func expectSnapshot(_ svg: String, named name: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Snapshots/\(name).svg")
        if ProcessInfo.processInfo.environment["TOY_RECORD_SNAPSHOTS"] != nil {
            try svg.write(to: file, atomically: true, encoding: .utf8)
            return
        }
        let recorded = try String(contentsOf: file, encoding: .utf8)
        #expect(svg == recorded, "\(name) differs from its snapshot. Record it again with TOY_RECORD_SNAPSHOTS=1.",
                sourceLocation: sourceLocation)
    }
}
