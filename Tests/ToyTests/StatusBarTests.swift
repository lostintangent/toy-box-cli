import Starling
import StarlingTesting
import Testing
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
        let host = TestHost(size: Size(columns: 58, rows: 30)) { app.body }
        app.drawer = .channelList
        app.focus.current = .channelList
        let bar = host.screen.split(separator: "\n", omittingEmptySubsequences: false)[29]
        #expect(bar.contains("   ⎋ close   "))
        #expect(!bar.contains("⌃N new"))
        // The toggles never drop.
        #expect(bar.hasPrefix(" ◧ ⌃B   "))
        #expect(bar.hasSuffix("⌃O □"))
    }

    /// Inside tmux, a key that's tmux's prefix is written twice, since tmux passes it on only when it's pressed twice.
    @Test func tmuxsPrefixIsWrittenTwice() async throws {
        let app = try await Studio.app()
        let tmux = TmuxClient(terminal: "ghostty 1.4.0", prefixes: [Key("b", .control)])
        let host = TestHost(size: Size(columns: 200, rows: 30),
                            capabilities: Capabilities(colorDepth: .truecolor, tmux: tmux)) { app.body }
        app.focus.current = .channelList
        let bar = host.screen.split(separator: "\n", omittingEmptySubsequences: false)[29]
        #expect(bar.hasPrefix(" ◧ ⌃B⌃B   "))
        #expect(bar.contains("⌃N new"))
    }
}
