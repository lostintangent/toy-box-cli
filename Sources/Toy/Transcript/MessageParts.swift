import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

/// What hangs off a message: a request's wash and quick replies, its attachments, and its reactions.
enum MessageParts {}

extension MessageParts {
    /// A request that waits on you: its words on the amber wash with an amber edge, a blank row above and below,
    /// then its quick replies as numbered chips and how to answer. A click on a chip picks it, as its number does: it
    /// sends, and takes the selection's fill, or while several requests are open it joins your reply. Once your reply
    /// is on its way the wash fades to the canvas.
    struct Request: View {
        let message: ChannelMessage
        /// Its words, less the mentions that lead them.
        let text: String
        let context: TranscriptRow.Context
        /// The quick reply you chose.
        var chosen: Int?
        /// How much of the wash is left as it fades.
        var shown = 1.0

        var body: some View {
            let theme = context.theme
            let quickReplies = context.quickReplies
            // The wash's own margins: two columns inside its edge and two at its end.
            let width = max(1, context.textWidth - 4)
            VStack(alignment: .leading, spacing: 0) {
                Text(" ")
                Markdown(text, agents: context.agents, theme: theme, highlight: context.highlight(message), width: width,
                         copies: context.copies)
                Text(" ")
                if !message.suggestedReplies.isEmpty {
                    QuickReplyChips(request: message, quickReplies: quickReplies, width: width, theme: theme,
                                    selected: chosen, choose: context.answer)
                    if let keys = quickReplies.keys(of: message) {
                        Text(quickReplies.joins(message.sequence) ? "Press \(keys) to add to your reply"
                             : "Press \(keys), or type a reply")
                            .foregroundStyle(theme.secondary)
                    }
                    Text(" ")
                }
            }
            .padding(.horizontal, 2)
            .background(theme.faded(theme.request, shown: shown))
            .overlay(alignment: .leading) { Bar("▎").foregroundStyle(theme.faded(theme.requestEdge, shown: shown)) }
        }
    }

    /// A request's quick replies as chips on the raise, each with its number in bold amber, numbered on across the
    /// open requests, and `+` in the secondary ink after its words while a choice joins your reply. One past 9 has no
    /// number, and a click still picks it. While its server isn't connected they wait in the secondary ink and take
    /// no clicks.
    struct QuickReplyChips: View {
        let request: ChannelMessage
        let quickReplies: QuickReplies
        let width: Int
        let theme: Theme
        var isConnected = true
        /// The quick reply chosen, which takes the selection's fill.
        var selected: Int?
        let choose: @MainActor (QuickReplies.Choice) -> Void

        var body: some View {
            let replies = request.suggestedReplies
            let ink = isConnected ? theme.waiting : theme.secondary
            let words = isConnected ? Color.default : theme.secondary
            let joins = quickReplies.joins(request.sequence) ? " +" : ""
            let numbers = replies.indices.map { quickReplies.number($0, of: request.sequence).map { "\($0) " } ?? "" }
            let labels = replies.indices.map { index in
                Text("\(Text(numbers[index]).bold().foregroundStyle(ink))\(Text(replies[index]).foregroundStyle(words))\(Text(joins).foregroundStyle(theme.secondary))")
            }
            Chips(labels: labels, widths: replies.indices.map { ColumnWidth.of(numbers[$0] + replies[$0] + joins) },
                  width: width, theme: theme, choose: { index in
                      guard isConnected else { return }
                      choose(QuickReplies.Choice(request: request.sequence, index: index, words: replies[index]))
                  }, selected: selected)
        }
    }

    /// A message's reactions as chips on the raise, as the Apple apps' `TranscriptReactionPill`: each kind's emoji,
    /// then up to three reactors as the stack, in the order they reacted, and how many more. Chips sit two columns
    /// apart and wrap. A click on one names who reacted in a panel under it, and a second click closes it.
    struct Reactions: View {
        let message: ChannelMessage
        let groups: [ChannelReactionGroup]
        let context: TranscriptRow.Context

        /// The reactors a chip shows faces for, as the Apple apps' pill does.
        static let faces = 3

        var body: some View {
            let theme = context.theme
            let lines = Chips.lines(groups.map(Self.columns), within: min(TranscriptRow.readingWidth, context.width))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines.indices, id: \.self) { line in
                    HStack(spacing: 2) {
                        ForEach(lines[line], id: \.self) { index in
                            let group = groups[index]
                            let chip = ChannelTranscript.Reactors(messageID: message.id, reaction: group.reaction)
                            // The stack's own half cell of edge is the gap after the emoji.
                            HStack(spacing: 0) {
                                Text(" \(group.presentation.emoji)")
                                Stack(group.agents.prefix(Self.faces).map { Tile($0, theme: theme) })
                                if group.agents.count > Self.faces {
                                    Text(" +\(group.agents.count - Self.faces)").foregroundStyle(theme.secondary)
                                }
                                Text(" ")
                            }
                            // The raise goes under what's tapped, so the pointer's fill shows over it.
                            .onTapGesture { context.showReactors(chip) }
                            .background(theme.raise)
                            // A click elsewhere only closes it, unless it lands on the composer's field or another
                            // chip, which take it too.
                            .popover(isPresented: Binding(get: { context.reactors == chip },
                                                          set: { if !$0 { context.showReactors(nil) } }),
                                     arrowEdge: .bottom) {
                                ReactorsPanel(group: group, theme: theme)
                            }
                        }
                    }
                }
            }
        }

        /// A chip's columns: a space, the emoji, the stack's two for each face and one more, how many more, and a space.
        private static func columns(_ group: ChannelReactionGroup) -> Int {
            let faces = min(group.agents.count, Self.faces)
            let more = group.agents.count > Self.faces ? 2 + String(group.agents.count - Self.faces).count : 0
            return 1 + ColumnWidth.of(group.presentation.emoji) + 2 * faces + 1 + more + 1
        }
    }

    /// Who reacted with one kind, in a raised panel under its chip: the emoji and ToyBoxKit's words for it in bold,
    /// then each reactor's avatar and name, in the order they reacted. It's as wide as its longest line and a column
    /// each side, 20 to 34 columns with its border, and a long name is cut short. Nothing in it lights, since nothing
    /// in it is clicked.
    struct ReactorsPanel: View {
        let group: ChannelReactionGroup
        let theme: Theme

        var body: some View {
            let heading = "\(group.presentation.emoji) \(group.presentation.label)"
            let longest = ([ColumnWidth.of(heading)] + group.agents.map { 3 + ColumnWidth.of($0.name) }).max() ?? 0
            Panel(width: min(34, max(20, longest + 4))) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(heading).bold().lineLimit(1)
                    ForEach(group.agents.indices, id: \.self) { index in
                        HStack(spacing: 0) {
                            Tile(group.agents[index], theme: theme)
                            Text(" \(group.agents[index].name)").lineLimit(1).truncationMode(.tail)
                        }
                    }
                }
                .padding(.horizontal, 1)
            }
            .hoverEffectDisabled()
        }
    }

    /// A message's pictures, with nothing under them, and its other files: a `▤` and each one's name, cut short in
    /// the middle. The transcript draws them, and a request beside the list draws its own.
    struct Attachments: View {
        let message: ChannelMessage
        let attachments: [ChannelAttachment]
        /// The channel's pictures, made for the terminal's cells.
        let pictures: Pictures
        let theme: Theme
        /// The widest the pictures run, which several narrow to fit two abreast.
        let width: Int
        /// Shows the message's picture at an index in the viewer, as a click on it does.
        let view: @MainActor (Int) -> Void
        /// Opens an attachment in its own app, as a click on a picture's file chip does where pictures are files.
        let open: @MainActor (ChannelAttachment) -> Void

        init(message: ChannelMessage, attachments: [ChannelAttachment], pictures: Pictures, theme: Theme, width: Int,
             view: @escaping @MainActor (Int) -> Void, open: @escaping @MainActor (ChannelAttachment) -> Void) {
            self.message = message
            self.attachments = attachments
            self.pictures = pictures
            self.theme = theme
            self.width = width
            self.view = view
            self.open = open
        }

        init(message: ChannelMessage, attachments: [ChannelAttachment], context: TranscriptRow.Context) {
            self.init(message: message, attachments: attachments, pictures: context.pictures, theme: context.theme,
                      width: context.textWidth, view: { context.view(message, $0) }, open: context.open)
        }

        @Environment(\.capabilities) private var capabilities
        @Environment(\.cellPixels) private var cellPixels
        @Environment(\.clock) private var clock

        /// How long a sized picture loads before its spinner and name show, as the viewer waits.
        static let patience = Duration.milliseconds(300)

        var body: some View {
            // With 16 colors or none, pictures are files.
            let pictures = capabilities.colorDepth > .ansi ? attachments.filter(\.isPicture) : []
            let files = attachments.filter { attachment in !pictures.contains { $0 == attachment } }
            VStack(alignment: .leading, spacing: 0) {
                if !pictures.isEmpty { pictureRows(pictures) }
                ForEach(files.indices, id: \.self) { file(files[$0]) }
            }
        }

        /// One picture in a box up to 36 by 8, or several, each up to 24 by 6, two columns apart, wrapping, and
        /// narrowed where two wouldn't fit abreast.
        @ViewBuilder private func pictureRows(_ pictures: [ChannelAttachment]) -> some View {
            let box = pictures.count == 1 ? Size(columns: min(36, max(1, width)), rows: 8)
                : Size(columns: min(24, max(1, (width - 2) / 2)), rows: 6)
            let perRow = max(1, (width + 2) / (box.columns + 2))
            let rows = stride(from: 0, to: pictures.count, by: perRow).map { Array(pictures[$0..<min($0 + perRow, pictures.count)]) }
            ForEach(rows.indices, id: \.self) { row in
                HStack(alignment: .top, spacing: 2) {
                    ForEach(rows[row].indices, id: \.self) { index in
                        // A click shows it in the viewer.
                        picture(rows[row][index], box: box).onTapGesture { view(row * perRow + index) }
                            .hoverEffectDisabled()
                    }
                }
            }
        }

        /// A picture alone. While it loads, one the server has sized holds the cells it will take on the raise, so
        /// nothing moves as it arrives, and after a moment a spinner and its name sit on their middle row, as the
        /// viewer shows a slow picture. One without a size shows its name in the secondary ink.
        @ViewBuilder private func picture(_ attachment: ChannelAttachment, box: Size) -> some View {
            let cell = cellPixels ?? TerminalImage.usualCell
            if let loaded = self.pictures.picture(attachment, box: box, cell: cell) {
                Image(loaded)
            } else if let size = self.pictures.size(of: attachment, box: box, cell: cell) {
                let pictures = self.pictures
                ZStack {
                    if pictures.isSlow(attachment, box: box, cell: cell) {
                        // A column inside each side keeps it off the tile's edges.
                        HStack(spacing: 1) {
                            ProgressView()
                            Text(attachment.displayName).lineLimit(1).truncationMode(.middle)
                        }
                        .foregroundStyle(theme.secondary)
                        .padding(.horizontal, 1)
                    }
                }
                .frame(width: size.columns, height: size.rows)
                .background(theme.raise)
                .task(id: attachment.url ?? attachment.name) {
                    do { try await clock.sleep(for: Self.patience) } catch { return }
                    pictures.markSlow(attachment, box: box, cell: cell)
                }
            } else {
                Text(attachment.displayName).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: box.columns, alignment: .leading)
            }
        }

        /// A file as a chip on the raise: `▤`, its name cut short in the middle, and its kind. A picture's opens in
        /// Preview with a click, since with no pictures to view that's the way to see it.
        @ViewBuilder private func file(_ attachment: ChannelAttachment) -> some View {
            let kind = attachment.kindDescription.map { "  \($0)" } ?? ""
            let chip = HStack(spacing: 0) {
                Text(" \(Text("▤").foregroundStyle(theme.secondary)) ")
                Text(attachment.displayName).lineLimit(1).truncationMode(.middle)
                Text("\(kind) ").foregroundStyle(theme.secondary).lineLimit(1)
            }
            // The raise goes under what's tapped, so the pointer's fill shows over it.
            if attachment.isPicture {
                chip.onTapGesture { open(attachment) }.background(theme.raise)
            } else {
                chip.background(theme.raise)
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
