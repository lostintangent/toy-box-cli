import Foundation
import Observation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

struct StatusBarTests {
    @Test func namesTheFirstOfTheLeastHealthyServers() {
        let live = StatusBar.Summary(servers: [("Studio", .connected, nil), ("Mini", .connected, nil)])
        #expect(live.words == "2 servers")
        let one = StatusBar.Summary(servers: [("Studio", .connected, nil)])
        #expect(one.words == "Studio")
        let failing = StatusBar.Summary(servers: [("Studio", .connecting, nil), ("Mini", .cannotConnect, nil),
                                                   ("Air", .cannotConnect, nil)])
        #expect(failing.words == "Can't connect to Mini")
        let back = StatusBar.Summary(servers: [("Studio", .reconnecting, nil), ("Mini", .connecting, nil)])
        #expect(back.words == "Reconnecting to Studio…")
    }

    /// On a narrow bar, Esc's key keeps its place at the end where it closes something, and the keys before it drop.
    @Test func escsWayBackHoldsItsPlaceAsTheBarNarrows() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 58, rows: 30), reduceMotion: true) { app.body }
        app.drawer = .channelList
        app.focus.current = .channelList
        let bar = host.screen.split(separator: "\n", omittingEmptySubsequences: false)[29]
        #expect(bar.contains("   ⎋ close   "))
        #expect(!bar.contains("⌃N new"))
        // The toggles never drop.
        #expect(bar.hasPrefix(" ◧ ⌃B   "))
        #expect(bar.hasSuffix("⌃O □"))
    }

    /// A click on a docked pane's toggle only shows or hides it, in one click: hiding gives the keyboard the pane had
    /// to the composer, and showing leaves the keyboard where it was.
    @Test func aClickOnAToggleOnlyShowsOrHidesItsPane() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .channelList
        // The corner cell counts as the toggle.
        host.click(at: Point(column: 0, row: 39))
        #expect(app.channelList.isHiddenWhenDocked)
        #expect(app.focus.current == .composer)
        host.click(at: Point(column: 1, row: 39))
        #expect(!app.channelList.isHiddenWhenDocked)
        #expect(app.focus.current == .composer)
        host.click(at: Point(column: 198, row: 39))
        #expect(app.overview.isHiddenWhenDocked)
        host.click(at: Point(column: 198, row: 39))
        #expect(!app.overview.isHiddenWhenDocked)
        #expect(app.focus.current == .composer)
        #expect(host.screen.split(separator: "\n", omittingEmptySubsequences: false)[39].hasSuffix("⌃O ◨"))
    }

    /// Inside tmux, a key that's tmux's prefix is written twice, since tmux passes it on only when it's pressed twice.
    @Test func tmuxsPrefixIsWrittenTwice() async throws {
        let app = try await Studio.app()
        let tmux = TmuxClient(terminal: "ghostty 1.4.0", prefixes: [Key("b", .control)])
        let host = TestHost(size: Size(columns: 200, rows: 30), reduceMotion: true,
                            capabilities: Capabilities(colorDepth: .truecolor, tmux: tmux)) { app.body }
        app.focus.current = .channelList
        let bar = host.screen.split(separator: "\n", omittingEmptySubsequences: false)[29]
        #expect(bar.hasPrefix(" ◧ ⌃B⌃B   "))
        #expect(bar.contains("⌃N new"))
    }

    /// The Inbox at the bar's end wears the strongest mark across every channel, `?` while one waits on you and `•`
    /// while one only holds a message for you, alone under 100 columns, and leaves once you're caught up. A click opens
    /// the first channel in its order, other than the open one, as its row's inbox, with the list out.
    @Test func theInboxWearsTheStrongestMarkAndAClickOpensTheFirst() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 34), playing: .dark) { app.body }
        func bar() -> Substring { host.screen.split(separator: "\n", omittingEmptySubsequences: false)[33] }
        #expect(bar().hasSuffix("    ?   ⌃O □"))
        host.click(at: try #require(host.points(of: "?").last { $0.row == 33 }))
        #expect(app.drawer == .channelList)
        #expect(app.channelList.inbox.open?.channelID == "trip-to-lisbon")
        #expect(app.focus.current == .inbox)
        host.press(.escape)

        var catalog = Studio.studio
        for index in catalog.channels.indices { catalog.channels[index].inbox.removeAll { $0.request == true } }
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        FakeServer.update(catalog, on: address)
        let catalogs = app.servers.catalogs
        for await waits in Observations({ catalogs.first?.channels.contains { !$0.requests.isEmpty } }) where waits == false {
            break
        }
        // Holiday season is quiet, so only the Inbox says what's for you elsewhere.
        app.open(try #require(app.servers.catalogs.last?.target("holiday-season")))
        host.update()
        #expect(bar().hasSuffix("    •   ⌃O □"))
        try expectSnapshot(host.svg(), named: "status-bar-96-dark-unread")

        for index in catalog.channels.indices { catalog.channels[index].inbox = [] }
        FakeServer.update(catalog, on: address)
        var mini = Studio.mini
        for index in mini.channels.indices { mini.channels[index].inbox = [] }
        let peer = try #require(app.servers.catalogs.last?.api.baseURL.absoluteString)
        FakeServer.update(mini, on: peer)
        for await caughtUp in Observations({ catalogs.allSatisfy { $0.channels.allSatisfy(\.inbox.isEmpty) } })
        where caughtUp { break }
        host.update()
        #expect(!bar().hasSuffix("•   ⌃O □") && !bar().hasSuffix("?   ⌃O □"))
    }
}
