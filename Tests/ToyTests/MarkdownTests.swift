import Starling
import StarlingTesting
import Testing
import ToyBoxKit
import TranscriptKit
@testable import Toy

/// A message's Markdown as TranscriptKit parses it, drawn in cells.
@MainActor
@Suite struct MarkdownTests {
    private let theme = Theme(background: Color(hex: 0x282C34), foreground: Color(hex: 0xFFFFFF), colorScheme: nil,
                              depth: .truecolor)

    private func host(_ source: String, columns: Int, rows: Int) -> TestHost {
        let markdown = Markdown(source, agents: [], theme: theme, width: columns)
        return TestHost(size: Size(columns: columns, rows: rows), reduceMotion: true) { markdown }
    }

    @Test func blocksSitALineApartAndListsSitTogether() {
        let host = host("# Plan\n\nShip the **list** first.\n\n- one\n- two\n\n---", columns: 24, rows: 10)
        #expect(host.screen == """
            Plan

            Ship the list first.

            • one
            • two

            ────────────────────────
            """)
        #expect(host.terminal.style(at: Point(column: 0, row: 0)).attributes == [.bold, .underline])
        #expect(host.terminal.style(at: Point(column: 9, row: 2)).attributes == .bold)
        #expect(host.terminal.style(at: Point(column: 0, row: 4)).foreground == theme.secondary)
    }

    /// A list whose items each fit on a line sits line under line, and once one wraps, each item gets a blank line
    /// before it.
    @Test func aListGetsAirOnceAnItemWraps() {
        #expect(host("- one\n- two", columns: 20, rows: 4).screen == "• one\n• two")
        #expect(host("- one long item\n- two", columns: 10, rows: 5).screen == """
            • one long
              item

            • two
            """)
    }

    /// A fold shows the message as it reads in full, cut where a line ends, never on a blank line, and counts the
    /// rows it hides, blank ones included.
    @Test func aFoldCutsTheRealRendering() {
        let source = "aaaa bbbb cccc dddd\n\nx\n\ny\n\nz"
        let markdown = Markdown(source, agents: [], theme: theme, width: 9)
        let fold = try! #require(markdown.fold(at: 5))
        #expect(fold.shown == 4 && fold.hidden == 4)
        let folded = Markdown(source, agents: [], theme: theme, width: 9, rows: fold.shown)
        #expect(TestHost(size: Size(columns: 9, rows: 6), reduceMotion: true) { folded }.screen == "aaaa bbbb\ncccc dddd\n\nx")
        let cut = Markdown("aaaa bbbb cccc dddd eeee ffff", agents: [], theme: theme, width: 9, rows: 2)
        #expect(TestHost(size: Size(columns: 9, rows: 3), reduceMotion: true) { cut }.screen == "aaaa bbbb\ncccc dddd")
        #expect(Markdown("a\n\nb\n\nc", agents: [], theme: theme, width: 9).fold(at: 5) == nil)
    }

    @Test func quotesHaveABarAndCodeIsRaisedAndHighlighted() {
        let host = host("> a quote that wraps across lines\n\n```swift\nlet name = \"toy\" // hi\n```", columns: 30, rows: 8)
        #expect(host.screen == """
            ▎ a quote that wraps across
            ▎ lines

             swift
             let name = "toy" // hi
            """)
        #expect(host.terminal.style(at: Point(column: 2, row: 0)).attributes == .italic)
        #expect(host.terminal.style(at: Point(column: 1, row: 4)).attributes == .bold)
        #expect(host.terminal.style(at: Point(column: 12, row: 4)).foreground == theme.finished)
        #expect(host.terminal.style(at: Point(column: 19, row: 4)).foreground == theme.secondary)
        #expect(host.terminal.style(at: Point(column: 28, row: 4)).background == theme.raise)
    }

    /// A Markdown block keeps to toy's inks: its marks and a link's destination in the secondary ink, a code span in
    /// the string color, and a link's label plain, since nothing in a code block opens.
    @Test func aMarkdownBlockKeepsToToysInks() throws {
        let host = host("```md\n- see `toy` at [docs](x)\n```", columns: 30, rows: 3)
        func style(_ words: String) throws -> Style { host.terminal.style(at: try #require(host.point(of: words))) }
        #expect(try style("- see").foreground == theme.secondary)
        #expect(try style("`toy`").foreground == theme.finished)
        #expect(try style("[docs]").foreground == .default)
        #expect(try !style("[docs]").attributes.contains(.underline))
        #expect(try style("(x)").foreground == theme.secondary)
    }

    /// A mention is bold, and one inside code is code, as TranscriptKit finds them.
    @Test func aMentionInCodeIsCode() {
        let ada = ChannelAgent(id: "ada", name: "Ada")
        let markdown = Markdown("@Ada and `@ada`", agents: [ada], theme: theme, width: 16)
        let host = TestHost(size: Size(columns: 16, rows: 1), reduceMotion: true) { markdown }
        #expect(host.terminal.style(at: Point(column: 0, row: 0)).attributes == .bold)
        #expect(host.terminal.style(at: Point(column: 9, row: 0)).attributes == [])
        #expect(host.terminal.style(at: Point(column: 9, row: 0)).background == theme.raise)
    }
}
