import Foundation
import Starling
import StarlingSyntax
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

/// A message's Markdown in cells, from the blocks TranscriptKit parses as the Apple apps parse them: paragraphs,
/// headings, list items, quotes, code, tables and rules. Inline, bold is bold, italic is italic, code sits on the
/// raise, a link is underlined in the link blue, and an @mention is bold in its agent's color. Each block is its own
/// view, so as a message grows only its last block lays out again.
///
/// Blocks sit a blank line apart, as the Mac sets the same space between all of its blocks. A list's items sit line
/// under line while each fits on one, and once any of them wraps, each gets a blank line before it, so long items
/// don't run together. A nested list is part of its parent's. A fold shows its first `rows`, cut where a line ends.
struct Markdown: View, Equatable {
    let blocks: [MarkdownBlock]
    let agents: [ChannelAgent]
    let theme: Theme
    let highlight: Highlight?
    /// Each block's rows at its width, and the blank rows before it.
    let layout: [(gap: Int, rows: Int)]
    /// The columns it's laid out in.
    let width: Int
    /// The rows a fold shows, or nil for all of them.
    private(set) var rows: Int?
    /// What a click on a code block's Copy Code copies through, or nil where code doesn't copy.
    let copies: CopiedCode?

    /// How Find marks what it looks for in a message.
    struct Highlight: Equatable {
        let query: String
        let background: Color
        var foreground: Color?
        var isBold = false
    }

    /// The Markdown in `source`, laid out `width` columns wide, showing only its first `rows` when a fold cuts it.
    init(_ source: String, agents: [ChannelAgent], theme: Theme, highlight: Highlight? = nil, width: Int,
         rows: Int? = nil, copies: CopiedCode? = nil) {
        blocks = MarkdownBlock.parse(source)
        self.agents = agents
        self.theme = theme
        self.highlight = highlight
        layout = Self.layout(blocks, width: width)
        self.width = width
        self.rows = rows
        self.copies = copies
    }

    var body: some View {
        VStack(alignment: .leading) {
            ForEach(shown.indices, id: \.self) { index in
                Block(kind: blocks[index].kind, markdown: self, gap: layout[index].gap, rows: shown[index])
            }
        }
    }

    static func == (lhs: Markdown, rhs: Markdown) -> Bool {
        lhs.blocks == rhs.blocks && lhs.agents == rhs.agents && lhs.theme == rhs.theme && lhs.highlight == rhs.highlight
            && lhs.width == rhs.width && lhs.rows == rhs.rows && lhs.copies === rhs.copies
    }

    /// The rows each block shows: all of them, or within a fold, those before the fold's end, the last block cut
    /// where a line ends. A table shows whole or not at all.
    private var shown: [Int?] {
        guard var left = rows else { return layout.map { _ in nil } }
        var shown: [Int?] = []
        for (index, block) in layout.enumerated() {
            left -= block.gap
            guard left > 0 else { break }
            if block.rows <= left {
                shown.append(nil)
            } else {
                if case .table = blocks[index].kind { break }
                shown.append(left)
            }
            left -= block.rows
        }
        return shown
    }

    /// The rows a fold shows of a message `rows` would cut short, and the rows it hides, or nil when it runs no more
    /// than `rows + 1`, so it shows whole: as many as fit in `rows` without ending on a blank line or in a table.
    func fold(at rows: Int) -> (shown: Int, hidden: Int)? { Self.fold(blocks, layout: layout, at: rows) }

    /// The same Markdown showing only its first `rows`.
    func folded(to rows: Int) -> Markdown {
        var folded = self
        folded.rows = rows
        return folded
    }

    /// The fold of `source` laid out `width` columns wide, as `fold(at:)` cuts it.
    static func fold(_ source: String, width: Int, at rows: Int) -> (shown: Int, hidden: Int)? {
        let blocks = MarkdownBlock.parse(source)
        return fold(blocks, layout: layout(blocks, width: width), at: rows)
    }

    private static func fold(_ blocks: [MarkdownBlock], layout: [(gap: Int, rows: Int)], at rows: Int)
        -> (shown: Int, hidden: Int)? {
        let total = layout.reduce(0) { $0 + $1.gap + $1.rows }
        guard total > rows + 1 else { return nil }
        var shown = 0
        for (index, block) in layout.enumerated() {
            guard shown + block.gap < rows else { break }
            if case .table = blocks[index].kind, shown + block.gap + block.rows > rows { break }
            shown = min(rows, shown + block.gap + block.rows)
        }
        return (shown, total - shown)
    }

    /// Each block's rows at `width`, and the blank rows before it: one between blocks, and between a list's items
    /// only once one of them wraps.
    static func layout(_ blocks: [MarkdownBlock], width: Int) -> [(gap: Int, rows: Int)] {
        let rows = blocks.map { Self.rows(of: $0.kind, width: width) }
        var layout: [(gap: Int, rows: Int)] = []
        var index = 0
        while index < blocks.count {
            guard case .listItem = blocks[index].kind else {
                layout.append((index == 0 ? 0 : 1, rows[index]))
                index += 1
                continue
            }
            var end = index
            while end < blocks.count, case .listItem = blocks[end].kind { end += 1 }
            let wraps = rows[index..<end].contains { $0 > 1 }
            for item in index..<end { layout.append((item == 0 ? 0 : item == index || wraps ? 1 : 0, rows[item])) }
            index = end
        }
        return layout
    }

    /// The rows a block takes `width` columns wide, as its view lays it out.
    private static func rows(of kind: MarkdownBlock.Kind, width: Int) -> Int {
        func wrapped(_ source: String, _ width: Int) -> Int {
            let plain = String(MarkdownBlock.parsedInlineMarkdown(source).characters)
            return plain.isEmpty ? 0 : plain.wrapped(toWidth: max(1, width)).count
        }
        switch kind {
        case .paragraph(let text), .heading(_, let text): return wrapped(text, width)
        case .listItem(let marker, let text, let depth):
            return wrapped(text, width - 2 * depth - ColumnWidth.of(Self.bullet(marker)) - 1)
        case .quote(let text): return wrapped(text, width - 2)
        case .code(_, let code):
            return 1 + code.wrapped(toWidth: max(1, width - 2)).count
        case .table(let rows): return Self.rows(ofTable: rows, width: width)
        case .rule: return 1
        }
    }

    /// A table's rows as Starling's `Table` lays it out: each column as wide as its widest cell, narrowed in
    /// proportion when they don't fit, its cells wrapped to it, and a line above, below and under the header.
    private static func rows(ofTable rows: [[String]], width: Int) -> Int {
        let cells = rows.map { $0.map { String(MarkdownBlock.parsedInlineMarkdown($0).characters) } }
        let columns = cells.map(\.count).max() ?? 0
        guard columns > 0 else { return 0 }
        var widths = [Int](repeating: 0, count: columns)
        for row in cells {
            for (column, cell) in row.enumerated() {
                widths[column] = max(widths[column], cell.split(separator: "\n").map { ColumnWidth.of($0) }.max() ?? 0)
            }
        }
        let frame = 1 + 3 * columns
        if widths.reduce(frame, +) > width {
            let room = max(columns, width - frame), total = max(1, widths.reduce(0, +))
            widths = widths.map { max(1, $0 * room / total) }
        }
        let heights = cells.map { row in
            row.enumerated().map { $1.isEmpty ? 1 : $1.wrapped(toWidth: widths[$0]).count }.max() ?? 1
        }
        return heights.reduce(0, +) + (rows.count > 1 ? 3 : 2)
    }

    /// A list item's marker as it's drawn: a bullet for `-`, `*` and `+`, and a number as it's written.
    fileprivate static func bullet(_ marker: String) -> String { ["-", "*", "+"].contains(marker) ? "•" : marker }

    /// Inline Markdown's text with its styles, its mentions and Find's matches, cut to its first `rows` lines
    /// `width` columns wide when a fold cuts it.
    fileprivate func inline(_ source: String, rows: Int? = nil, width: Int = 0) -> Text {
        var characters: Int?
        if let rows {
            let plain = String(MarkdownBlock.parsedInlineMarkdown(source).characters)
            let lines = plain.wrapped(toWidth: max(1, width))
            if rows < lines.count { characters = plain.distance(from: plain.startIndex, to: lines[rows - 1].endIndex) }
        }
        return Self.inline(source, agents: agents, theme: theme, highlight: highlight, characters: characters)
    }

    /// One block's text with its inline styles, and Find's matches in it marked, cut to its first `characters`.
    static func inline(_ source: String, agents: [ChannelAgent], theme: Theme, highlight: Highlight?,
                       characters: Int? = nil) -> Text {
        var parsed = MarkdownBlock.parsedInlineMarkdown(source)
        if let characters {
            parsed = AttributedString(parsed[..<parsed.index(parsed.startIndex, offsetByCharacters: characters)])
        }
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
        let gap: Int
        /// The rows it shows when a fold cuts it, or nil for all of them.
        let rows: Int?

        var body: some View {
            content.padding(.top, gap)
        }

        @ViewBuilder
        private var content: some View {
            let theme = markdown.theme
            let width = markdown.width
            switch kind {
            case .paragraph(let text):
                markdown.inline(text, rows: rows, width: width)
            case .heading(let level, let text):
                markdown.inline(text, rows: rows, width: width).bold().underline(level == 1)
            case .listItem(let marker, let text, let depth):
                let bullet = Markdown.bullet(marker)
                HStack(alignment: .top, spacing: 1) {
                    Text(bullet).foregroundStyle(theme.secondary)
                    markdown.inline(text, rows: rows, width: width - 2 * depth - ColumnWidth.of(bullet) - 1)
                }
                .padding(.leading, 2 * depth)
            case .quote(let text):
                markdown.inline(text, rows: rows, width: width - 2).italic()
                    .padding(.leading, 2)
                    .background(alignment: .leading) { Bar("▎").foregroundStyle(theme.rule) }
            case .code(let language, let code):
                let lines = rows.map { $0 - 1 }
                VStack(alignment: .leading) {
                    CodeHeader(language: language, code: code, width: width - 2, copies: markdown.copies, theme: theme)
                    if lines.map({ $0 > 0 }) ?? true {
                        Text(code: Self.cut(code, to: lines, width: width - 2),
                             language: Language(named: language) ?? .common, styles: theme.syntax)
                    }
                }
                .padding(.horizontal, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.raise)
            case .table(let rows):
                Table(rows.map { $0.map { markdown.inline($0) } }, rule: theme.rule)
            case .rule:
                Divider().foregroundStyle(theme.rule)
            }
        }

        /// Code's first `lines` lines `width` columns wide, or all of it.
        private static func cut(_ code: String, to lines: Int?, width: Int) -> String {
            guard let lines else { return code }
            let wrapped = code.wrapped(toWidth: max(1, width))
            return lines < wrapped.count ? String(code[..<wrapped[lines - 1].endIndex]) : code
        }
    }
}

/// A code block's header, its first line: its language, or "Code" when it names none, as the Mac labels it, and
/// `❐ Copy Code`, which copies the code as it was written and says `✓ Copied` in the finished green for a moment,
/// ending in the same column. Where the header runs short the language is cut first, then the words go and `❐` stays.
private struct CodeHeader: View {
    let language: String
    let code: String
    /// The columns inside the raise's margins.
    let width: Int
    let copies: CopiedCode?
    let theme: Theme

    var body: some View {
        let name = language.isEmpty ? "Code" : language
        // The words stay while the language keeps a few columns beside them.
        let words = ColumnWidth.of(name) + 2 + ColumnWidth.of("❐ Copy Code") <= width
            || width >= 2 + ColumnWidth.of("❐ Copy Code") + 4
        HStack(spacing: 0) {
            Text(name).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 2)
            if let copies {
                if let until = copies.copiedUntil(code) {
                    TimelineView(.explicit([until])) { context in label(copied: context.date < until, words: words) }
                        .onTapGesture { copies.copy([code]) }
                } else {
                    label(copied: false, words: words).onTapGesture { copies.copy([code]) }
                }
            }
        }
    }

    private func label(copied: Bool, words: Bool) -> Text {
        copied ? Text(words ? "✓ Copied" : "✓").foregroundStyle(theme.finished)
            : Text(words ? "❐ Copy Code" : "❐").foregroundStyle(theme.secondary, hovered: .default)
    }
}
