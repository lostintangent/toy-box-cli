import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// One row of the transcript as ToyBoxClient's list makes them: a divider, an agent's message, your message, a
/// system line, a message on its way, the paging row, or what an empty channel says. Each owns the gap below it.
struct TranscriptRow: View, Equatable {
    let row: TranscriptListRow
    let context: Context
    /// Whether it's the message you're on while browsing, which wears the selection's fill and the accent's bar.
    var isSelected = false
    /// Whether a collapsed message shows all its lines.
    var isExpanded = false

    /// What every row draws with. It's a value, so a row whose row and context haven't changed doesn't draw again.
    struct Context: Equatable {
        let agents: [ChannelAgent]
        /// The messages on their way, by ID.
        let sending: [UUID: ChannelOutbox.Message]
        /// The looking and working reactions agents' statuses put on messages, by sequence.
        let statusReactions: [Int: [ChannelReaction]]
        /// The sequences of the messages you bookmarked.
        let bookmarks: Set<Int>
        let isLoadingOlder: Bool
        let historyError: String?
        let theme: Theme
        /// The server's accent, which marks the message you're on.
        let accent: Color
        /// The columns at each side, two or one where the transcript is narrower than 70.
        let margin: Int
        /// The transcript's width, inside its margins.
        let width: Int
        /// The start of today, which day dividers are named from.
        let today: Date
        /// The days, time zone and locale that times are written in.
        let calendar: Calendar
        /// What Find looks for while it's open, the messages it matches, and the one it's on.
        let find: (query: String, matches: Set<Int>, current: Int?)?

        /// Under 70 columns with its margins, the transcript drops its avatar column: a run's tile moves into its
        /// header and a system line's icon to the edge.
        var isCompact: Bool { margin == 1 }
        /// The avatar column's width, which a run's tile and a system line's icon sit in.
        var avatarColumn: Int { isCompact ? 0 : 4 }
        /// The widest a message's words run.
        var textWidth: Int { min(TranscriptRow.readingWidth, width - avatarColumn) }

        init(store: ChannelStore, agents: [ChannelAgent], theme: Theme, accent: Color, columns: Int, now: Date,
             calendar: Calendar, find: TranscriptFind) {
            self.agents = agents
            sending = Dictionary(store.sending.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            statusReactions = store.statusReactions
            bookmarks = Set(store.bookmarks)
            isLoadingOlder = store.isLoadingOlder
            historyError = store.historyError
            self.theme = theme
            self.accent = accent
            margin = columns < 70 ? 1 : 2
            width = max(1, columns - 2 * margin)
            today = calendar.startOfDay(for: now)
            self.calendar = calendar
            self.find = find.isPresented && find.hasQuery
                ? (find.query, Set(find.matches.map(\.sequence)), find.selectedSequence) : nil
        }

        static func == (lhs: Context, rhs: Context) -> Bool {
            lhs.agents == rhs.agents && lhs.sending == rhs.sending && lhs.statusReactions == rhs.statusReactions
                && lhs.bookmarks == rhs.bookmarks && lhs.isLoadingOlder == rhs.isLoadingOlder
                && lhs.historyError == rhs.historyError && lhs.theme == rhs.theme && lhs.accent == rhs.accent
                && lhs.margin == rhs.margin && lhs.width == rhs.width && lhs.today == rhs.today
                && lhs.calendar == rhs.calendar
                && lhs.find?.query == rhs.find?.query && lhs.find?.matches == rhs.find?.matches
                && lhs.find?.current == rhs.find?.current
        }

        /// A message's time of day, as its header shows it.
        func time(of message: ChannelMessage) -> String {
            (try? Date(message.timestamp, strategy: .iso8601)).map { Times.time($0, calendar: calendar) } ?? ""
        }

        /// How Find marks a message's matches: the current one on the accent in the canvas's ink, and the rest on the
        /// selection's fill.
        func highlight(_ message: ChannelMessage) -> MessageText.Highlight? {
            guard let find, find.matches.contains(message.sequence) else { return nil }
            return message.sequence == find.current
                ? MessageText.Highlight(query: find.query, background: accent, foreground: theme.canvasInk)
                : MessageText.Highlight(query: find.query, background: theme.selection)
        }
    }

    /// The widest a message's text runs, so a line stays readable at 200 columns.
    static let readingWidth = 100

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Selected(isSelected: isSelected, context: context, content: content.padding(.horizontal, context.margin))
            // The gap below, a blank row between messages and none between stacked system lines.
            if row.gapBelow >= TranscriptSpacing.entry { Text(" ") }
        }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch row.content {
            case .divider(let divider): DividerLine(divider: divider, context: context)
            case .item(let item):
                switch item.content {
                case .agent(let agentID, let entry):
                    AgentEntry(agentID: agentID, entry: entry, isExpanded: isExpanded, context: context)
                case .user(let message): YourMessage(text: message.text, time: context.time(of: message), note: nil,
                                                     message: message, context: context)
                case .system(let messages): SystemLine(messages: messages, context: context)
                }
            case .sending(let id):
                if let message = context.sending[id] { Sending(message: message, context: context) }
            case .olderHistory: OlderHistory(context: context)
            case .empty: EmptyChannel(context: context)
            }
        }
    }
}

/// A rule across the transcript where a day begins, named "Today", "Yesterday" or its date, and where unread
/// messages begin, in the unread blue and ended by "New". One rule does both when they begin together.
private struct DividerLine: View {
    let divider: TranscriptDivider
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let rule = divider.unread ? theme.unread : theme.rule
        HStack(spacing: 0) {
            if let day = divider.day {
                Text(TranscriptDivider.dayLabel(for: day, now: context.today, calendar: context.calendar)).bold().foregroundStyle(theme.secondary)
                Text(" ")
            }
            Rule().foregroundStyle(rule)
            if divider.unread { Text(" \(Text("New").bold())").foregroundStyle(theme.unread) }
        }
    }
}

/// A light line across whatever space it's offered, one row tall.
struct Rule: View {
    var body: some View {
        Canvas { region in
            _ = region.draw(String(repeating: "─", count: max(0, region.size.columns)), at: Point(column: 0, row: 0))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 1)
    }
}

/// One message of an agent's run. The run's first has the agent's tile in the avatar column and a header with
/// their name, who it's to and the time. A later one has a header only when who it's to changes.
private struct AgentEntry: View {
    let agentID: String
    let entry: AgentRunEntry
    let isExpanded: Bool
    let context: TranscriptRow.Context

    var body: some View {
        let agent = ChannelAgent(id: agentID, in: context.agents)
        let isWaiting = entry.request == .pending
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if !context.isCompact {
                    if entry.startsRun { Tile(agent).frame(width: context.avatarColumn, alignment: .leading) }
                    else { Text(" ").frame(width: context.avatarColumn) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    // A bookmarked message gets its header back, so its mark has a line to sit on.
                    if entry.showHeader || context.bookmarks.contains(entry.message.sequence) { header(agent) }
                    if !isWaiting {
                        content
                        parts
                    }
                }
            }
            // A request's wash starts a column early, so its edge stands just left of the words above it.
            if isWaiting {
                HStack(alignment: .top, spacing: 0) {
                    if !context.isCompact { Text("   ") }
                    MessageParts.Request(message: entry.message, text: entry.body, context: context)
                        .frame(maxWidth: TranscriptRow.readingWidth + 1, alignment: .leading)
                }
                HStack(alignment: .top, spacing: 0) {
                    if !context.isCompact { Text(" ").frame(width: context.avatarColumn) }
                    parts
                }
            }
        }
    }

    /// The words, collapsed to five lines when it's coordination that runs past six.
    @ViewBuilder private var content: some View {
        let width = context.textWidth
        if entry.collapsible, !isExpanded, let lines = MessageParts.Collapsed.lines(of: entry.body, width: width) {
            MessageParts.Collapsed(lines: lines, context: context)
        } else {
            MessageText.markdown(entry.body, agents: context.agents, theme: context.theme,
                                 highlight: context.highlight(entry.message))
                .frame(maxWidth: TranscriptRow.readingWidth, alignment: .leading)
        }
    }

    /// The message's files and its reactions.
    @ViewBuilder private var parts: some View {
        let message = entry.message
        if let attachments = message.attachments, !attachments.isEmpty {
            MessageParts.Attachments(attachments: attachments, context: context)
        }
        let reactions = ChannelReactionGroup.groups(for: message, agents: context.agents,
                                                    statusReactions: context.statusReactions[message.sequence] ?? [])
        if !reactions.isEmpty { MessageParts.Reactions(groups: reactions, context: context) }
    }

    private func header(_ agent: ChannelAgent) -> some View {
        let theme = context.theme
        return HStack(spacing: 0) {
            if entry.startsRun, context.isCompact {
                Tile(agent)
                Text(" ")
            }
            if entry.startsRun {
                // A removed agent is named as ToyBoxKit names it, in italic.
                if agent.deleted == true { Text(agent.name).italic().foregroundStyle(theme.secondary).lineLimit(1) }
                else { Text(agent.name).bold().lineLimit(1).truncationMode(.tail) }
            }
            if let addressee = entry.addressee {
                Text("\(entry.startsRun ? " " : "")→ \(addressee)").foregroundStyle(theme.secondary).lineLimit(1)
            }
            Text(" \(context.time(of: entry.message))").foregroundStyle(theme.secondary).lineLimit(1)
            if context.bookmarks.contains(entry.message.sequence) { Text(" ⚑").foregroundStyle(theme.unread) }
            if entry.request == .pending {
                Text("   \(Text("? Needs your reply").bold())").foregroundStyle(theme.waiting).lineLimit(1)
            } else if entry.request == .acknowledged {
                Text("   ✓ Replied").foregroundStyle(theme.secondary).lineLimit(1)
            }
        }
    }
}

/// Your own message, at the right on the yours wash, at most 80% of the transcript's width, with its time or what
/// became of it under it.
private struct YourMessage: View {
    let text: String
    let time: String
    /// Said under it in place of the time: that it's sending, or that it didn't send.
    let note: Text?
    /// The message once the server has it, whose reactions and bookmark sit beside its time.
    var message: ChannelMessage?
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let reactions = message.map {
            ChannelReactionGroup.groups(for: $0, agents: context.agents,
                                        statusReactions: context.statusReactions[$0.sequence] ?? [])
        } ?? []
        VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                MessageText.markdown(text, agents: context.agents, theme: theme,
                                     highlight: message.flatMap(context.highlight)).padding(.horizontal, 1)
                    .background(theme.yours).frame(maxWidth: max(1, context.width * 4 / 5), alignment: .trailing)
            }
            // One line ending at the right margin: its reactions, its bookmark, then its time.
            HStack(alignment: .top, spacing: 0) {
                Spacer(minLength: 0)
                if !reactions.isEmpty { MessageParts.Reactions(groups: reactions, context: context); Text(" ") }
                if let message, context.bookmarks.contains(message.sequence) { Text("⚑ ").foregroundStyle(theme.unread) }
                note ?? Text(time).foregroundStyle(theme.secondary)
            }
        }
    }
}

/// A message the outbox holds: sending, or red once it didn't send.
private struct Sending: View {
    let message: ChannelOutbox.Message
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let note = switch message.state {
        case .sending: Text("Sending").foregroundStyle(theme.secondary)
        case .notSent: Text("\(Text("! Not sent").bold().foregroundStyle(theme.error))")
        }
        YourMessage(text: message.text, time: "", note: note, context: context)
    }
}

/// A system group: its icon in the avatar column, then its words in the secondary ink. Joins and leaves merge, as
/// in "Ada and 3 others joined the channel", and artifacts shared together read as one sentence.
private struct SystemLine: View {
    let messages: [ChannelMessage]
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let type = messages.first?.system?.type
        HStack(alignment: .top, spacing: 0) {
            Text(context.isCompact ? "\(Self.icon(for: type)) " : " \(Self.icon(for: type))")
                .foregroundStyle(type == "tasks_completed" ? theme.finished : theme.secondary)
                .frame(width: max(2, context.avatarColumn), alignment: .leading)
            sentence.foregroundStyle(theme.secondary).frame(maxWidth: TranscriptRow.readingWidth, alignment: .leading)
        }
    }

    /// ToyBoxKit's words for the group, with a changed value in ink and an artifact's title underlined in ink.
    private var sentence: Text {
        let ink = Color.default
        let contents = messages.compactMap(\.system)
        if contents.count > 1, let membership = ChannelSystemContent.membership(contents) {
            return Text(verbatim: "\(membership.names) \(membership.action)")
        }
        if let group = ChannelArtifactGroup(messages, agents: context.agents) {
            var text = Text("")
            var rest = group.sentence.utf16[...]
            for (index, entry) in group.entries.enumerated() {
                let start = group.sentence.utf16.index(group.sentence.utf16.startIndex, offsetBy: group.titleOffset(at: index))
                let end = group.sentence.utf16.index(start, offsetBy: entry.artifact.title.utf16.count)
                let title = Text(verbatim: entry.artifact.title).underline().foregroundStyle(ink)
                text = Text("\(text)\(String(rest[..<start]) ?? "")\(title)")
                rest = group.sentence.utf16[end...]
            }
            return Text("\(text)\(String(rest) ?? "")")
        }
        guard let content = contents.first else { return Text("") }
        let sentence = content.rendered(agents: context.agents)
        let phrase = ChannelSystemContent.phrase(for: content)
        guard sentence.hasPrefix(phrase), sentence.count > phrase.count else { return Text(verbatim: sentence) }
        let value = sentence.dropFirst(phrase.count)
        return Text("\(phrase)\(Text(verbatim: String(value)).foregroundStyle(ink))")
    }

    static func icon(for type: String?) -> String {
        switch type {
        case "member_joined": "+"
        case "member_left": "−"
        case "artifact_shared", "artifact_removed": "▤"
        case "tasks_completed": "✓"
        case "routine_scheduled", "routine_edited", "routine_deleted": "◷"
        default: "✎"
        }
    }
}

/// The row above the oldest loaded message while there's more history: what loading it is doing.
private struct OlderHistory: View {
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            if let error = context.historyError {
                Text("\(Text("!").bold().foregroundStyle(theme.error)) \(error)").foregroundStyle(theme.secondary)
            } else if context.isLoadingOlder {
                ProgressView().foregroundStyle(theme.secondary)
                Text(" Loading earlier messages").foregroundStyle(theme.secondary)
            } else {
                Text(" ")
            }
            Spacer(minLength: 0)
        }
    }
}

/// What a channel with nothing in it yet says, in the web's words.
private struct EmptyChannel: View {
    let context: TranscriptRow.Context

    var body: some View {
        VStack(alignment: .center, spacing: 0) {
            Text("Your lead is getting started")
            Text("Send a message or type @ to add a member").foregroundStyle(context.theme.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

extension Tile {
    /// An agent's tile: their initial on their avatar's fill, or on the Apple apps' cyan without one.
    init(_ agent: ChannelAgent) {
        self.init(initial: agent.deleted == true ? "×" : Self.initial(of: agent.name),
                  fill: Color(hex: agent.avatar?.color) ?? Color(hex: Self.channelFill)!,
                  ink: Color(hex: agent.avatar?.resolvedInk) ?? .rgb(255, 255, 255))
    }
}

/// The message you're on while browsing: the selection's fill across the row, and the accent's bar in its first
/// column beside every line it covers.
struct Selected<Content: View>: View {
    let isSelected: Bool
    let context: TranscriptRow.Context
    let content: Content

    var body: some View {
        if isSelected {
            content.background(context.theme.selection).overlay(alignment: .leading) {
                Canvas { region in
                    for row in 0..<region.size.rows { _ = region.draw(Glyphs.cursor, at: Point(column: 0, row: row)) }
                }
                .foregroundStyle(context.accent)
                .frame(width: 1)
            }
        } else {
            content
        }
    }
}
