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
        let app = try await OverviewTests.app()
        let host = TestHost(size: size, playing: colorScheme) { app.body }
        host.press(Key("k", .control))
        host.type(query)
        try expectSnapshot(host.svg(), named: "palette-\(size.columns)-\(colorScheme)\(query.isEmpty ? "" : "-\(query)")")
    }

    @Test(arguments: [Size(columns: 140, rows: 42), Size(columns: 58, rows: 34)])
    func theKeys(size: Size) async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: size, playing: .dark) { app.body }
        host.press(Key("?"))
        try expectSnapshot(host.svg(), named: "keys-\(size.columns)-dark")
        // Any key closes them, and does nothing else.
        host.press(Key("j"))
        #expect(!host.screen.contains("Quit, keeping the draft"))
        #expect(app.focus.current == .channelList)
    }

    /// ⌃K then Enter takes you to the channel that needs you most.
    @Test func controlKThenEnterOpensTheChannelThatNeedsYouMost() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.press(Key(.enter))
        #expect(app.openChannel?.channelID == "trip-to-lisbon")
        #expect(!app.palette.isOpen)
        #expect(app.focus.current == .channelList)
    }

    /// The group with the best match leads, so ⌃K, `her` and Enter opens Hero directions, which starts with it, rather
    /// than Show Overview, which only has its letters in order.
    @Test func theBestMatchLeads() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.type("her")
        host.press(Key(.enter))
        #expect(app.reader.session.artifact?.id == "hero")
    }

    /// Typing narrows every group to what matches, and Enter on a task shows it in the overview.
    @Test func aQueryNarrowsToItsMatchesAndATaskOpensInTheOverview() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        host.press(Key("k", .control))
        host.type("design the")
        #expect(!host.screen.contains("Trip to Lisbon"))
        host.press(Key(.enter))
        host.advance(by: .milliseconds(200))
        #expect(app.focus.current == .overview)
        #expect(app.overview.cursor == .task("design"))
    }

    @Test func aQueryRanksWholeTextsThenPrefixesThenContainingThenLettersInOrder() {
        let titles = ["Design the hero", "Other", "h-e-r-o tasks", "Hero directions", "hero", "Shared notes"]
        let ranked = titles.ranked(matching: "Hero") { $0 }
        #expect(ranked.map(\.element) == ["hero", "Hero directions", "Design the hero", "h-e-r-o tasks"])
        #expect(ranked.map(\.match.kind) == [.exact, .prefix, .contains, .letters])
        #expect(ranked[3].match.offsets == [0, 2, 4, 6])
        // Case, accents and punctuation don't count, as in the Mac's channel choices.
        #expect(TextMatch("studio-demo", in: "Studio demo")?.kind == .exact)
        #expect(TextMatch("cafe", in: "Café")?.kind == .exact)
        #expect(TextMatch("", in: "anything")?.kind == .exact)
    }

    @Test func theMatchedLettersDrawBold() {
        let match = TextMatch("dsh", in: "Design the hero")
        let host = TestHost(size: Size(columns: 20, rows: 1)) { Text("Design the hero", highlighting: match) }
        #expect(host.screen == "Design the hero")
        let bold = (0..<15).filter { host.terminal.style(at: Point(column: $0, row: 0)).attributes.contains(.bold) }
        #expect(bold == [0, 2, 8])
    }
}
