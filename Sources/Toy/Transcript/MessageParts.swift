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
                Markdown(text, agents: context.agents, theme: theme, highlight: context.highlight(message), width: width)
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

    /// A message's pictures, with nothing under them, and its other files: a `▤` and each one's name, cut short in
    /// the middle.
    struct Attachments: View {
        let message: ChannelMessage
        let attachments: [ChannelAttachment]
        let context: TranscriptRow.Context

        @Environment(\.capabilities) private var capabilities
        @Environment(\.cellPixels) private var cellPixels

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
                        // A click shows it in the viewer.
                        picture(rows[row][index], box: box).onTapGesture { context.view(message, row * perRow + index) }
                    }
                }
            }
        }

        /// A picture alone, or its name in the secondary ink while it loads.
        @ViewBuilder private func picture(_ attachment: ChannelAttachment, box: Size) -> some View {
            if let loaded = context.pictures.picture(attachment, box: box, cell: cellPixels ?? TerminalImage.usualCell) {
                Image(loaded)
            } else {
                Text(attachment.displayName).foregroundStyle(context.theme.secondary).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: box.columns, alignment: .leading)
            }
        }

        /// A file as a chip on the raise: `▤`, its name cut short in the middle, and its kind. A picture's opens in
        /// Preview with a click, since with no pictures to view that's the way to see it.
        @ViewBuilder private func file(_ attachment: ChannelAttachment) -> some View {
            let theme = context.theme
            let kind = attachment.contentType?.localizedDescription.map { "  \($0)" } ?? ""
            let chip = HStack(spacing: 0) {
                Text(" \(Text("▤").foregroundStyle(theme.secondary)) ")
                Text(attachment.displayName).lineLimit(1).truncationMode(.middle)
                Text("\(kind) ").foregroundStyle(theme.secondary).lineLimit(1)
            }
            .background(theme.raise)
            if attachment.isImage {
                chip.onTapGesture { context.open(attachment) }
            } else {
                chip
            }
        }
    }

    /// An agent's message to another agent, which shows its first five rows as it reads in full, and how many
    /// more, once it runs past six, as the Mac clips its collapsible body. A click on how many more shows it all.
    struct Collapsed: View {
        let markdown: Markdown
        let fold: (shown: Int, hidden: Int)
        let context: TranscriptRow.Context
        let expand: () -> Void

        /// The rows a fold shows at most.
        static let rows = 5

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                markdown
                Text("… \(fold.hidden) more lines").italic().foregroundStyle(context.theme.secondary)
                    .onTapGesture { expand() }
            }
        }
    }
}
