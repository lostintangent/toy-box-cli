import Starling
import ToyBoxKit
import TranscriptKit

/// A message's Markdown in cells, from the blocks TranscriptKit parses as the Apple apps parse them: paragraphs,
/// headings, list items, quotes, code, tables and rules, each with its inline styles. Each block is its own view, so
/// as a message grows only its last block lays out again.
struct Markdown: View, Equatable {
    let blocks: [MarkdownBlock]
    let agents: [ChannelAgent]
    let theme: Theme
    let highlight: MessageText.Highlight?

    var body: some View {
        VStack(alignment: .leading) {
            ForEach(blocks.indices, id: \.self) { index in
                Block(kind: blocks[index].kind, markdown: self,
                      gap: index > 0 && !Self.isListItem(blocks[index - 1].kind, then: blocks[index].kind))
            }
        }
    }

    /// A list's items sit line under line, and every other block has a blank line before it.
    private static func isListItem(_ previous: MarkdownBlock.Kind, then block: MarkdownBlock.Kind) -> Bool {
        if case .listItem = previous, case .listItem = block { return true }
        return false
    }

    /// Inline Markdown's text with its styles, its mentions and Find's matches.
    fileprivate func inline(_ source: String) -> Text {
        MessageText.inline(source, agents: agents, theme: theme, highlight: highlight)
    }

    private struct Block: View, Equatable {
        let kind: MarkdownBlock.Kind
        let markdown: Markdown
        let gap: Bool

        var body: some View {
            content.padding(.top, gap ? 1 : 0)
        }

        @ViewBuilder
        private var content: some View {
            let theme = markdown.theme
            switch kind {
            case .paragraph(let text):
                markdown.inline(text)
            case .heading(let level, let text):
                markdown.inline(text).bold().underline(level == 1)
            case .listItem(let marker, let text, let depth):
                HStack(alignment: .top, spacing: 1) {
                    // A bullet for `-`, `*` and `+`, and a number as it's written.
                    Text(["-", "*", "+"].contains(marker) ? "•" : marker).foregroundStyle(theme.secondary)
                    markdown.inline(text)
                }
                .padding(.leading, 2 * depth)
            case .quote(let text):
                markdown.inline(text).italic()
                    .padding(.leading, 2)
                    .background(alignment: .leading) {
                        Canvas { region in
                            for row in 0..<region.size.rows {
                                region.draw("▎", at: Point(column: 0, row: row), style: region.style.foreground(theme.rule))
                            }
                        }
                        .frame(width: 1)
                    }
            case .code(let language, let code):
                VStack(alignment: .leading) {
                    if !language.isEmpty { Text(language).foregroundStyle(theme.secondary) }
                    CodeHighlighting.text(code, language: language, theme: theme)
                }
                .padding(.horizontal, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.raise)
            case .table(let rows):
                Table(rows.map { $0.map(markdown.inline) }, rule: theme.rule)
            case .rule:
                Divider().foregroundStyle(theme.rule)
            }
        }
    }
}
