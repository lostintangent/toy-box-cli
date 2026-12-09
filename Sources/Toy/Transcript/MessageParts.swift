import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

/// What hangs off a message: a request's wash and quick replies, its attachments, and its reactions.
enum MessageParts {}

extension MessageParts {
    /// A request that waits on you: its words on the amber wash with an amber edge, a blank row above and below,
    /// then its quick replies as numbered chips and how to answer.
    struct Request: View {
        let message: ChannelMessage
        /// Its words, less the mentions that lead them.
        let text: String
        let context: TranscriptRow.Context

        var body: some View {
            let theme = context.theme
            let replies = message.suggestedReplies
            // The wash's own margins: two columns inside its edge and two at its end.
            let width = max(1, context.textWidth - 4)
            VStack(alignment: .leading, spacing: 0) {
                Text(" ")
                Markdown(text, agents: context.agents, theme: theme, highlight: context.highlight(message))
                Text(" ")
                if !replies.isEmpty {
                    Chips(labels: replies.enumerated().map { index, label in
                        Text("\(Text("\(index + 1)").bold().foregroundStyle(theme.waiting)) \(label)")
                    }, widths: replies.enumerated().map { ColumnWidth.of("\($0.offset + 1) \($0.element)") }, width: width,
                          theme: theme)
                    Text(replies.count == 1 ? "Press 1, or type a reply" : "Press 1–\(replies.count), or type a reply")
                        .foregroundStyle(theme.secondary)
                    Text(" ")
                }
            }
            .padding(.horizontal, 2)
            .background(theme.request)
            .overlay(alignment: .leading) { Bar("▎").foregroundStyle(theme.requestEdge) }
        }
    }

    /// A message's reactions as chips: each kind's emoji, then up to three reactors' initials in their colors and
    /// how many more.
    struct Reactions: View {
        let groups: [ChannelReactionGroup]
        let context: TranscriptRow.Context

        var body: some View {
            let theme = context.theme
            let labels = groups.map { group -> Text in
                let initials = group.agents.prefix(3).reduce(Text("")) { text, agent in
                    Text("\(text)\(Text(Tile.initial(of: agent.name)).bold().foregroundStyle(theme.text(agent.avatar?.color ?? Tile.channelFill, on: theme.raise)))")
                }
                let more = group.agents.count > 3 ? Text(" +\(group.agents.count - 3)").foregroundStyle(theme.secondary) : Text("")
                return Text("\(group.presentation.emoji) \(initials)\(more)")
            }
            // Measured as the label's own characters, so a wide initial or a two-digit count lays out right.
            let widths = groups.map { group in
                ColumnWidth.of(group.presentation.emoji + " " + group.agents.prefix(3).map { Tile.initial(of: $0.name) }.joined()
                               + (group.agents.count > 3 ? " +\(group.agents.count - 3)" : ""))
            }
            Chips(labels: labels, widths: widths, width: min(TranscriptRow.readingWidth, context.width), theme: theme)
        }
    }

    /// A message's files: a `▤` and each one's name, cut short in the middle.
    struct Attachments: View {
        let attachments: [ChannelAttachment]
        /// Whether the message is the one you're on, where a picture's caption says how to open it.
        let isSelected: Bool
        let context: TranscriptRow.Context

        @Environment(\.capabilities) private var capabilities
        @Environment(\.cellPixels) private var cellPixels

        /// The cell's size in pixels where the terminal hasn't said, as most terminals draw them.
        static let usualCell = Size(columns: 8, rows: 17)

        var body: some View {
            // With 16 colors or none, pictures are files.
            let pictures = capabilities.colorDepth > .ansi ? attachments.filter(\.isImage) : []
            let files = attachments.filter { attachment in !pictures.contains { $0 == attachment } }
            VStack(alignment: .leading, spacing: 0) {
                if !pictures.isEmpty { pictureRows(pictures) }
                ForEach(files.indices, id: \.self) { file(files[$0]) }
            }
        }

        /// One picture in a box up to 36 by 8, or several, each up to 24 by 6, two columns apart, wrapping.
        @ViewBuilder private func pictureRows(_ pictures: [ChannelAttachment]) -> some View {
            let box = pictures.count == 1 ? Size(columns: 36, rows: 8) : Size(columns: 24, rows: 6)
            let perRow = max(1, (context.textWidth + 2) / (box.columns + 2))
            let rows = stride(from: 0, to: pictures.count, by: perRow).map { Array(pictures[$0..<min($0 + perRow, pictures.count)]) }
            ForEach(rows.indices, id: \.self) { row in
                HStack(alignment: .top, spacing: 2) {
                    ForEach(rows[row].indices, id: \.self) { index in
                        picture(rows[row][index], box: box, isLone: pictures.count == 1)
                    }
                }
            }
        }

        /// A picture over its caption: its name, a lone one's size too, and `o open` while the message is selected.
        private func picture(_ attachment: ChannelAttachment, box: Size, isLone: Bool) -> some View {
            let theme = context.theme
            let loaded = context.pictures.picture(attachment, box: box, cell: cellPixels ?? Self.usualCell)
            let size = isLone ? loaded?.bytes.map { " · \(ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file))" } : nil
            let caption = "\(attachment.displayName)\(size ?? "")"
            let open = isSelected ? Text("  \(Text("o").bold().foregroundStyle(.default)) open") : Text("")
            // As wide as the picture or its caption, whichever is wider, within the box.
            let width = min(box.columns, max(loaded?.image.size.columns ?? 0,
                                             ColumnWidth.of(caption) + (isSelected ? 8 : 0)))
            return VStack(alignment: .leading, spacing: 0) {
                if let loaded { Image(loaded.image) }
                Text("\(caption)\(open)").foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.middle)
            }
            .frame(width: width, alignment: .leading)
        }

        /// A file as a chip on the raise: `▤`, its name cut short in the middle, and its kind.
        private func file(_ attachment: ChannelAttachment) -> some View {
            let theme = context.theme
            let kind = attachment.contentType?.localizedDescription.map { "  \($0)" } ?? ""
            return HStack(spacing: 0) {
                Text(" \(Text("▤").foregroundStyle(theme.secondary)) ")
                Text(attachment.displayName).lineLimit(1).truncationMode(.middle)
                Text("\(kind) ").foregroundStyle(theme.secondary).lineLimit(1)
            }
            .background(theme.raise)
        }
    }

    /// An agent's message to another agent, which reads as five lines and how many more once it runs past six, as
    /// the Apple apps collapse coordination.
    struct Collapsed: View {
        let lines: [String]
        let context: TranscriptRow.Context

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<5, id: \.self) { Text(lines[$0]) }
                Text("… \(lines.count - 5) more lines").italic().foregroundStyle(context.theme.secondary)
            }
        }

        /// The message's lines at `width` when there are more than six, or nil when it shows whole.
        static func lines(of markdown: String, width: Int) -> [String]? {
            let lines = MarkdownBlock.plainText(markdown).wrapped(toWidth: width).map(String.init)
            return lines.count > 6 ? lines : nil
        }
    }
}
