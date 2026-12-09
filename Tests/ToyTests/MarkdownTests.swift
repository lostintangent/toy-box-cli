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
        let markdown = Markdown(source, agents: [], theme: theme)
        return TestHost(size: Size(columns: columns, rows: rows)) { markdown }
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

    /// A mention is bold, and one inside code is code, as TranscriptKit finds them.
    @Test func aMentionInCodeIsCode() {
        let ada = ChannelAgent(id: "ada", name: "Ada")
        let markdown = Markdown("@Ada and `@ada`", agents: [ada], theme: theme)
        let host = TestHost(size: Size(columns: 16, rows: 1)) { markdown }
        #expect(host.terminal.style(at: Point(column: 0, row: 0)).attributes == .bold)
        #expect(host.terminal.style(at: Point(column: 9, row: 0)).attributes == [])
        #expect(host.terminal.style(at: Point(column: 9, row: 0)).background == theme.raise)
    }

    @Test func sqlKeywordsCountInAnyCase() {
        let text = CodeHighlighting.text("SELECT name from people", language: "sql", theme: theme)
        let host = TestHost(size: Size(columns: 30, rows: 1)) { text }
        #expect(host.terminal.style(at: Point(column: 0, row: 0)).attributes == .bold)
        #expect(host.terminal.style(at: Point(column: 12, row: 0)).attributes == .bold)
        #expect(host.terminal.style(at: Point(column: 7, row: 0)).attributes == [])
    }
}
