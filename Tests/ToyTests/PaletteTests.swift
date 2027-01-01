import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

/// The palette and the keys over Launch site, as design.md draws them.
@Suite(.timeLimit(.minutes(1)))
struct PaletteTests {
    /// With nothing typed in dark, and with "her" typed in light, as the design's two pictures have it, then narrow.
    @Test(arguments: [(Size(columns: 140, rows: 42), ColorScheme.dark, ""), (Size(columns: 140, rows: 42), .light, "her"),
                      (Size(columns: 58, rows: 34), .dark, "")])
    func thePaletteOverTheFrame(size: Size, colorScheme: ColorScheme, query: String) async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: size, playing: colorScheme) { app.body }
        host.press(Key("k", .control))
        host.type(query)
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try host.expectSnapshot("palette-\(size.columns)-\(colorScheme)\(query.isEmpty ? "" : "-\(query)")")
    }

    @Test(arguments: [Size(columns: 140, rows: 42), Size(columns: 58, rows: 34)])
    func theKeys(size: Size) async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: size, playing: .dark) { app.body }
        host.press(Key("?"))
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try host.expectSnapshot("keys-\(size.columns)-dark")
        // Any key closes them, and does nothing else.
        host.press(Key("j"))
        #expect(!host.screen.contains("Quit, keeping the draft"))
        #expect(app.focus.current == .channelList)
    }

    /// A click outside the palette closes it, while a form keeps what's typed, so a click outside one does nothing.
    @Test func aClickOutsideClosesThePaletteButNotAForm() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.click(at: .zero)
        #expect(!app.palette.isOpen)
        host.press(Key("n", .control))
        host.click(at: .zero)
        #expect(app.management.flow != nil)
    }

    @Test func controlKThenEnterOpensTheChannelThatNeedsYouMost() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.press(Key(.enter))
        #expect(app.openChannel?.channelID == "trip-to-lisbon")
        #expect(!app.palette.isOpen)
        #expect(app.focus.current == .channelList)
    }

    /// An agent's row keeps its name ahead of a status or role too long for the row, which is cut short instead.
    @Test func anAgentsNameStaysAheadOfItsStatus() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 40, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.type("ada")
        let row = try #require(host.rows.first { $0.contains("Wiring") })
        #expect(row.contains("Ada"))
    }

    /// The group with the best match leads, so ⌃K, `her` and Enter opens Hero directions, which starts with it, rather
    /// than Show Overview, which only has its letters in order.
    @Test func theBestMatchLeads() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.type("her")
        host.press(Key(.enter))
        #expect(app.reader.session.artifact?.id == "hero")
    }

    /// Typing narrows every group to what matches, and Enter on a task shows it in the overview.
    @Test func aQueryNarrowsToItsMatchesAndATaskOpensInTheOverview() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.type("design the")
        #expect(!host.screen.contains("Trip to Lisbon"))
        host.press(Key(.enter))
        host.advance(by: .milliseconds(200))
        #expect(app.focus.current == .overview)
        #expect(app.overview.cursor == .task("design"))
    }
}
