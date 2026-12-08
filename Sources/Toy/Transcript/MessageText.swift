import Foundation
import Starling
import ToyBoxKit
import TranscriptKit

/// A message's Markdown, parsed into blocks by TranscriptKit as the Apple apps parse it and drawn by Starling: bold,
/// italic, code on the raise, links underlined in the link blue, and an @mention bold in its agent's color.
enum MessageText {
    static func markdown(_ source: String, agents: [ChannelAgent], theme: Theme) -> Markdown {
        let blocks = MarkdownBlock.parse(source).map { block -> Markdown.Block in
            let inline = { (text: String) in Self.inline(text, agents: agents, theme: theme) }
            return switch block.kind {
            case .paragraph(let text): .paragraph(inline(text))
            case .heading(let level, let text): .heading(level: level, inline(text))
            case .listItem(let marker, let text, let depth): .listItem(marker: marker, inline(text), depth: depth)
            case .quote(let text): .quote(inline(text))
            case .code(let language, let code): .code(language: language, code)
            case .table(let rows): .table(rows.map { $0.map(inline) })
            case .rule: .rule
            }
        }
        return Markdown(blocks, style: MarkdownStyle(secondary: theme.secondary, rule: theme.rule, raise: theme.raise,
                                                     string: theme.finished))
    }

    /// One block's text with its inline styles.
    static func inline(_ source: String, agents: [ChannelAgent], theme: Theme) -> Text {
        let parsed = MarkdownBlock.parsedInlineMarkdown(source)
        let handles = Dictionary(agents.map { ($0.handle, $0) }, uniquingKeysWith: { first, _ in first })
        var text = Text("")
        for run in parsed.runs {
            let intent = run.inlinePresentationIntent ?? []
            for piece in Self.mentions(in: String(parsed[run.range].characters), handles: handles) {
                var part = Text(verbatim: piece.text)
                if intent.contains(.stronglyEmphasized) || piece.agent != nil { part = part.bold() }
                if intent.contains(.emphasized) { part = part.italic() }
                if intent.contains(.strikethrough) { part = part.strikethrough() }
                if intent.contains(.code) { part = part.background(theme.raise) }
                if let url = run.link {
                    part = part.underline().foregroundStyle(theme.link).link(url.absoluteString)
                } else if let agent = piece.agent, !intent.contains(.code) {
                    part = part.foregroundStyle(theme.text(agent.avatar?.color ?? Tile.channelFill))
                }
                text = Text("\(text)\(part)")
            }
        }
        return text
    }

    /// A run's text in pieces, each @mention of an agent apart, as the Apple apps mark one.
    private static func mentions(in text: String, handles: [String: ChannelAgent]) -> [(text: String, agent: ChannelAgent?)] {
        guard text.contains("@") else { return [(text, nil)] }
        var pieces: [(text: String, agent: ChannelAgent?)] = []
        var rest = text[...]
        while let match = rest.firstMatch(of: mention) {
            guard let agent = handles[String(match.1).lowercased()] else {
                pieces.append((String(rest[..<match.range.upperBound]), nil))
                rest = rest[match.range.upperBound...]
                continue
            }
            let at = rest.index(before: match.1.startIndex)
            pieces.append((String(rest[..<at]), nil))
            pieces.append((String(rest[at..<match.1.endIndex]), agent))
            rest = rest[match.1.endIndex...]
        }
        if !rest.isEmpty { pieces.append((String(rest), nil)) }
        return pieces
    }

    nonisolated(unsafe) private static let mention = /(?:^|[^a-zA-Z0-9-])@([a-zA-Z0-9][a-zA-Z0-9-]*)/
}
