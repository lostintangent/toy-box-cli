import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

/// A message's Markdown in cells, from the blocks TranscriptKit parses as the Apple apps parse them: paragraphs,
/// headings, list items, quotes, code, tables and rules. Inline, bold is bold, italic is italic, code sits on the
/// raise, a link is underlined in the link blue, and an @mention is bold in its agent's color. Each block is its own
/// view, so as a message grows only its last block lays out again.
struct Markdown: View, Equatable {
    let blocks: [MarkdownBlock]
    let agents: [ChannelAgent]
    let theme: Theme
    let highlight: Highlight?

    /// How Find marks what it looks for in a message.
    struct Highlight: Equatable {
        let query: String
        let background: Color
        var foreground: Color?
        var isBold = false
    }

    init(_ source: String, agents: [ChannelAgent], theme: Theme, highlight: Highlight? = nil) {
        blocks = MarkdownBlock.parse(source)
        self.agents = agents
        self.theme = theme
        self.highlight = highlight
    }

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
        Self.inline(source, agents: agents, theme: theme, highlight: highlight)
    }

    /// One block's text with its inline styles, and Find's matches in it marked.
    static func inline(_ source: String, agents: [ChannelAgent], theme: Theme, highlight: Highlight?) -> Text {
        let parsed = MarkdownBlock.parsedInlineMarkdown(source)
        let handles = Dictionary(agents.map { ($0.handle, $0) }, uniquingKeysWith: { first, _ in first })
        let mentions = parsed.mentions.compactMap { mention in handles[mention.handle].map { (mention.range, $0) } }
        let found = highlight.map { TranscriptFindPattern($0.query).ranges(in: String(parsed.characters)) } ?? []
        var text = Text("")
        var offset = 0
        for run in parsed.runs {
            let intent = run.inlinePresentationIntent ?? []
            for piece in Self.pieces(of: run.range, in: parsed, mentions: mentions) {
                for (segment, isFound) in Self.split(piece.text, at: offset, by: found) {
                    var part = Text(segment)
                    if intent.contains(.stronglyEmphasized) || piece.agent != nil { part = part.bold() }
                    if intent.contains(.emphasized) { part = part.italic() }
                    if intent.contains(.strikethrough) { part = part.strikethrough() }
                    if intent.contains(.code) { part = part.background(theme.raise) }
                    if let url = run.link {
                        part = part.underline().foregroundStyle(theme.link).link(url.absoluteString)
                    } else if let agent = piece.agent {
                        part = part.foregroundStyle(theme.text(agent.avatar?.color ?? Tile.channelFill))
                    }
                    if isFound, let highlight {
                        part = part.background(highlight.background)
                        if let foreground = highlight.foreground { part = part.foregroundStyle(foreground) }
                        if highlight.isBold { part = part.bold() }
                    }
                    text = Text("\(text)\(part)")
                }
                offset += piece.text.utf16.count
            }
        }
        return text
    }

    /// A piece of text that starts `offset` UTF-16 units into its block, cut where Find's matches begin and end.
    private static func split(_ text: String, at offset: Int, by found: [Range<Int>]) -> [(String, Bool)] {
        let end = offset + text.utf16.count
        let cuts = found.filter { $0.lowerBound < end && $0.upperBound > offset }
        guard !cuts.isEmpty else { return [(text, false)] }
        func index(_ unit: Int) -> String.Index {
            text.utf16.index(text.startIndex, offsetBy: min(max(unit - offset, 0), text.utf16.count))
        }
        var segments: [(String, Bool)] = []
        var start = offset
        for cut in cuts {
            if cut.lowerBound > start { segments.append((String(text[index(start)..<index(cut.lowerBound)]), false)) }
            let upper = min(cut.upperBound, end)
            segments.append((String(text[index(max(cut.lowerBound, start))..<index(upper)]), true))
            start = upper
        }
        if start < end { segments.append((String(text[index(start)..<index(end)]), false)) }
        return segments.filter { !$0.0.isEmpty }
    }

    /// A run's text in pieces, each of TranscriptKit's mentions of an agent apart, which leave out code and links.
    private static func pieces(of run: Range<AttributedString.Index>, in parsed: AttributedString,
                               mentions: [(range: Range<AttributedString.Index>, agent: ChannelAgent)])
        -> [(text: String, agent: ChannelAgent?)] {
        var pieces: [(text: String, agent: ChannelAgent?)] = []
        var start = run.lowerBound
        for mention in mentions where mention.range.lowerBound < run.upperBound && mention.range.upperBound > start {
            let lower = max(mention.range.lowerBound, start), upper = min(mention.range.upperBound, run.upperBound)
            if start < lower { pieces.append((String(parsed[start..<lower].characters), nil)) }
            pieces.append((String(parsed[lower..<upper].characters), mention.agent))
            start = upper
        }
        if start < run.upperBound { pieces.append((String(parsed[start..<run.upperBound].characters), nil)) }
        return pieces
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
                    .background(alignment: .leading) { Bar("▎").foregroundStyle(theme.rule) }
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
