import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
@testable import Toy

/// Which server `toy` opens and saves.
@Suite(.timeLimit(.minutes(1)))
final class ToyAppTests {
    /// A suite named by a path keeps its plist there, out of the user's preferences.
    private let suite = URL.temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)")
    private var defaults: UserDefaults { UserDefaults(suiteName: suite.path)! }
    private var saved: String? { ChannelServers.saved(in: defaults) }

    deinit { try? FileManager.default.removeItem(at: suite.appendingPathExtension("plist")) }

    private func app(_ address: String?, saves: Bool = true) throws -> ToyApp {
        try .scratch(address, defaults: defaults, saves: saves)
    }

    @Test func anotherAddressIsSavedOnlyOnceItsServerAnswers() async throws {
        let studio = FakeServer.host(FakeServer.server(named: "Studio"))
        try await app(studio).connect()
        #expect(saved == studio)

        let away = FakeServer.host(nil)
        await #expect(throws: (any Error).self) { try await self.app(away).connect() }
        #expect(saved == studio)

        let once = try app(away, saves: false)
        try await once.connect()
        #expect(once.servers.catalogs.map(\.api.baseURL.absoluteString) == [away])
        #expect(saved == studio)
    }

    /// Restart writes what was just typed and names the channel to open, and the new version lands
    /// there in place of the channel that needs you most.
    @Test func restartKeepsTheDraftAndLandsOnTheSameChannel() async throws {
        let folder = URL.temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let app = try await Studio.app(folder: folder)
        let gallery = try #require(app.servers.catalogs.first?.target("gallery"))
        app.open(gallery)
        let host = TestHost { app.body }
        app.focus.current = .composer
        host.type("Ship it tonight")
        #expect(app.updater.restartEnvironment() == ["TOY_CHANNEL": gallery.identifier])
        let drafts = folder.appending(path: "Drafts", directoryHint: .isDirectory)
        let saved = try FileManager.default.contentsOfDirectory(at: drafts, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.map { try String(contentsOf: $0, encoding: .utf8) }
        #expect(saved.contains { $0.contains("Ship it tonight") })

        let restarted = try ToyApp.scratch(FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: Studio.studio,
                                                           channels: [Studio.launchSite, Studio.gallery]), now: Studio.now)
        let target = try #require(restarted.servers.catalogs.first?.target("gallery"))
        await restarted.land(on: target)
        #expect(restarted.openChannel == target)
        #expect(restarted.focus.current == .composer)
    }

    /// `toy` lands on the channel waiting for your reply with the composer taking the keyboard and no drawer out, so
    /// a digit answers at once. With no channel to open, the list comes out and has the keyboard.
    @Test func landingGivesTheComposerTheKeyboard() async throws {
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: Studio.studio,
                                     channels: [Studio.launchSite])
        let app = try ToyApp.scratch(studio, now: Studio.now)
        await app.land()
        #expect(app.openChannel?.channelID == "launch-site")
        #expect(app.focus.current == .composer)
        #expect(app.drawer != .channelList)

        let empty = try ToyApp.scratch(FakeServer.host(FakeServer.server(named: "Empty")))
        await empty.land()
        #expect(empty.openChannel == nil)
        #expect(empty.focus.current == .channelList)
        #expect(empty.drawer == .channelList)
    }

    /// Dragging a docked pane's edge resizes it within its limits, and the width you leave outlives quitting. A
    /// terminal too narrow for it holds the pane back, so the transcript keeps 80 columns, without forgetting it.
    @Test func aDraggedPaneKeepsItsWidth() async throws {
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: Studio.studio,
                                     channels: [Studio.launchSite])
        let app = try ToyApp.scratch(studio, defaults: defaults, saves: true, now: Studio.now)
        try await app.connect()
        await app.land()
        let host = TestHost(size: Size(columns: 200, rows: 30)) { app.body }
        // The docked list is 32 columns at 200, its edge's rule in its last.
        host.drag(from: Point(column: 31, row: 10), to: Point(column: 39, row: 10))
        #expect(app.widths[.channelList] == 40)
        host.drag(from: Point(column: 39, row: 10), to: Point(column: 90, row: 10))
        #expect(app.widths[.channelList] == 48)
        #expect(Panes(columns: 120, widths: app.widths).channelList == 40)
        #expect(Panes(columns: 200, widths: app.widths).channelList == 48)
        // The overview's edge is its first column, so it widens as it's dragged left.
        let overview = Panes(columns: 200, widths: app.widths).overview
        host.drag(from: Point(column: 200 - overview, row: 10), to: Point(column: 197 - overview, row: 10))
        #expect(app.widths[.overview] == overview + 3)
        let reopened = try ToyApp.scratch(studio, defaults: defaults, saves: true, now: Studio.now)
        #expect(reopened.widths[.channelList] == 48)
    }

    @Test func theSavedServerReopensWithoutACheckWhileItsAway() async throws {
        let studio = FakeServer.host(FakeServer.server(named: "Studio"))
        try await app(studio).connect()
        FakeServer.stop(studio)

        let reopened = try app(studio.uppercased() + "/")
        try await reopened.connect()
        #expect(reopened.servers.catalogs.map(\.api.baseURL.absoluteString) == [studio])
        #expect(saved == studio)
    }
}
