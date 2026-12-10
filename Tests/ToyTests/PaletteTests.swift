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
        try expectSnapshot(host.svg(), named: "palette-\(size.columns)-\(colorScheme)\(query.isEmpty ? "" : "-\(query)")")
    }

    @Test(arguments: [Size(columns: 140, rows: 42), Size(columns: 58, rows: 34)])
    func theKeys(size: Size) async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: size, playing: .dark) { app.body }
        host.press(Key("?"))
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try expectSnapshot(host.svg(), named: "keys-\(size.columns)-dark")
        // Any key closes them, and does nothing else.
        host.press(Key("j"))
        #expect(!host.screen.contains("Quit, keeping the draft"))
        #expect(app.focus.current == .channelList)
    }

    /// A click on the frame under the palette only closes it, giving the keyboard back, so the list under it doesn't
    /// take it, while one that lands on the composer's field gives the composer the keyboard too. A form keeps what's typed, so a click under it
    /// does nothing at all.
    @Test func aClickUnderThePaletteOnlyClosesItOrLandsInTheComposer() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42), reduceMotion: true) { app.body }
        func point(of words: String) throws -> Point {
            let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
            let row = try #require(rows.lastIndex { $0.contains(words) })
            return Point(column: rows[row].distance(from: rows[row].startIndex, to: rows[row].range(of: words)!.lowerBound),
                         row: row)
        }
        let recipes = try point(of: "Recipe box"), composer = try point(of: "@mention an agent")
        let open = app.openChannel
        app.focus.current = .transcript
        host.press(Key("k", .control))
        host.click(at: recipes)
        #expect(!app.palette.isOpen)
        #expect(app.focus.current == .transcript)
        #expect(app.openChannel == open)
        host.press(Key("k", .control))
        host.click(at: composer)
        #expect(!app.palette.isOpen)
        #expect(app.focus.current == .composer)

        host.press(Key("n", .control))
        host.click(at: recipes)
        host.click(at: composer)
        #expect(app.management.flow != nil)
        #expect(app.focus.current == .management)
        #expect(app.openChannel == open)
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
        let row = try #require(host.screen.split(separator: "\n").first { $0.contains("Wiring") })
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
