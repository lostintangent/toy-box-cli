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
    /// Whether its menu is open, which keeps the pointer's fill across it.
    var isLit = false
    /// Whether a collapsed message shows all its lines.
    var isExpanded = false
    /// Shows a collapsed message whole, as a click on how many more lines it has does.
    var expand: () -> Void = {}
    /// The message's actions, in the menu ⏎ or a right-click opens.
    let menu: Menu

    static func == (lhs: TranscriptRow, rhs: TranscriptRow) -> Bool {
        lhs.row == rhs.row && lhs.context == rhs.context && lhs.isSelected == rhs.isSelected
            && lhs.isLit == rhs.isLit && lhs.isExpanded == rhs.isExpanded
    }

    /// What a message's menu reads its actions from and does them with. The menu's binding and its actions are made
    /// only as the row draws, so a row that hasn't changed costs nothing more.
    struct Menu {
        let model: ChannelTranscript.Model
        let reply: (ChannelAgent) -> Void
        let view: ((ChannelMessage, Int) -> Void)?
    }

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
        /// The rows the transcript shows at once.
        let height: Int
        /// The start of today, which day dividers are named from.
        let today: Date
        /// The days, time zone and locale that times are written in.
        let calendar: Calendar
        /// The channel's pictures, made for the terminal's cells.
        let pictures: Pictures
        /// What Find looks for while it's open, the messages it matches, and the one it's on.
        let find: (query: String, matches: Set<Int>, current: Int?)?
        /// Shows a message's picture at an index in the viewer, as a click on it does.
        let view: @MainActor (ChannelMessage, Int) -> Void
        /// Opens an attachment in its own app, as a click on a picture's file chip does where pictures are files.
        let open: @MainActor (ChannelAttachment) -> Void
        /// Opens a shared artifact in the reader, as a click on its title does.
        let read: @MainActor (ChannelArtifact) -> Void
        /// The open requests' quick replies, numbered on across them.
        let quickReplies: QuickReplies
        /// Picks a quick reply, as a click on its chip does.
        let answer: @MainActor (QuickReplies.Choice) -> Void
        /// The quick reply you chose for a request, and when your reply went on its way, which its fade runs from.
        let answering: ChannelTranscript.Answer?
        /// What a click on a code block's Copy Code copies through.
        let copies: CopiedCode
        /// The reaction chip whose reactors are open.
        let reactors: ChannelTranscript.Reactors?
        /// Opens a chip's reactors, closes them on a second click, or with nil closes any.
        let showReactors: @MainActor (ChannelTranscript.Reactors?) -> Void

        /// Under 70 columns with its margins, the transcript drops its avatar column: a run's tile moves into its
        /// header and a system line's icon to the edge.
        var isCompact: Bool { margin == 1 }
        /// The avatar column's width, which a run's tile and a system line's icon sit in.
        var avatarColumn: Int { isCompact ? 0 : 4 }
        /// The widest a message's words run.
        var textWidth: Int { TranscriptRow.textWidth(columns: width + 2 * margin) }

        init(store: ChannelStore, agents: [ChannelAgent], theme: Theme, accent: Color, columns: Int, rows: Int,
             now: Date, calendar: Calendar, pictures: Pictures, find: TranscriptFind,
             view: @escaping @MainActor (ChannelMessage, Int) -> Void,
             open: @escaping @MainActor (ChannelAttachment) -> Void,
             read: @escaping @MainActor (ChannelArtifact) -> Void,
             answer: @escaping @MainActor (QuickReplies.Choice) -> Void, answering: ChannelTranscript.Answer?,
             copies: CopiedCode, reactors: ChannelTranscript.Reactors?,
             showReactors: @escaping @MainActor (ChannelTranscript.Reactors?) -> Void) {
            self.agents = agents
            sending = Dictionary(store.sending.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            statusReactions = store.statusReactions
            bookmarks = Set(store.bookmarks)
            isLoadingOlder = store.isLoadingOlder
            historyError = store.historyError
            self.theme = theme
            self.accent = accent
            margin = Panes.margin(columns: columns)
            width = max(1, columns - 2 * margin)
            height = rows
            self.pictures = pictures
            today = calendar.startOfDay(for: now)
            self.calendar = calendar
            self.find = find.isPresented && find.hasQuery
                ? (find.query, Set(find.matches.map(\.sequence)), find.selectedSequence) : nil
            self.view = view
            self.open = open
            self.read = read
            quickReplies = QuickReplies(store.requests)
            self.answer = answer
            self.answering = answering
            self.copies = copies
            self.reactors = reactors
            self.showReactors = showReactors
        }

        static func == (lhs: Context, rhs: Context) -> Bool {
            lhs.agents == rhs.agents && lhs.sending == rhs.sending && lhs.statusReactions == rhs.statusReactions
                && lhs.bookmarks == rhs.bookmarks && lhs.isLoadingOlder == rhs.isLoadingOlder
                && lhs.historyError == rhs.historyError && lhs.theme == rhs.theme && lhs.accent == rhs.accent
                && lhs.margin == rhs.margin && lhs.width == rhs.width && lhs.height == rhs.height
                && lhs.today == rhs.today
                && lhs.calendar == rhs.calendar && lhs.pictures === rhs.pictures
                && lhs.find?.query == rhs.find?.query && lhs.find?.matches == rhs.find?.matches
                && lhs.find?.current == rhs.find?.current && lhs.quickReplies == rhs.quickReplies && lhs.answering == rhs.answering
                && lhs.copies === rhs.copies
                && lhs.reactors == rhs.reactors
        }

        /// A message's reactions, with the looking and working ones agents' statuses put on it.
        func reactions(for message: ChannelMessage) -> [ChannelReactionGroup] {
            ChannelReactionGroup.groups(for: message, agents: agents, statusReactions: statusReactions[message.sequence] ?? [])
        }

        /// A message's time of day, as its header shows it.
        func time(of message: ChannelMessage) -> String {
            (try? Date(message.timestamp, strategy: .iso8601)).map { Times.time($0, calendar: calendar) } ?? ""
        }

        /// How Find marks a message's matches: the current one in bold on the accent, and the rest on the selection's
        /// fill.
        func highlight(_ message: ChannelMessage) -> Markdown.Highlight? {
            guard let find, find.matches.contains(message.sequence) else { return nil }
            guard message.sequence == find.current else {
                return Markdown.Highlight(query: find.query, background: theme.selection)
            }
            let (fill, ink) = theme.onAccent(accent)
            return Markdown.Highlight(query: find.query, background: fill, foreground: ink, isBold: true)
        }
    }

    /// The widest a message's text runs, so a line stays readable at 200 columns.
    static let readingWidth = 100

    /// The widest a message's words run in a transcript `columns` wide: inside its margins and its avatar column,
    /// and never past the reading width.
    static func textWidth(columns: Int) -> Int {
        let avatarColumn = Panes.isCompact(columns: columns) ? 0 : 4
        return min(readingWidth, columns - 2 * Panes.margin(columns: columns) - avatarColumn)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The menu hangs under the message's words, past its avatar, and not under the gap below.
            Selected(isSelected: isSelected, isLit: isLit, accent: context.accent, theme: context.theme,
                     content: content.padding(.horizontal, context.margin))
                .contextMenu(isPresented: menu.model.showsMenu(of: row, views: menu.view != nil),
                             indent: context.margin + context.avatarColumn) {
                    let actions = menu.model.actions(for: row, views: menu.view != nil)
                    ForEach(actions.indices, id: \.self) { index in
                        let action = actions[index]
                        if action.followsDivider { Divider() }
                        Button(action.title, role: action.isDestructive ? .destructive : nil) {
                            menu.model.perform(action, on: row, reply: menu.reply, view: menu.view)
                        }
                        .keyboardShortcut(action.key)
                    }
                }
            // The gap below, a blank row between messages and none between stacked system lines. The paging row
            // always keeps one off what follows.
            if row.gapBelow >= TranscriptSpacing.entry || row.id == TranscriptListRow.olderHistoryID { Text(" ") }
        }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch row.content {
            case .divider(let divider): DividerLine(divider: divider, context: context)
            case .item(let item):
                switch item.content {
                case .agent(let agentID, let entry):
                    AgentEntry(agentID: agentID, entry: entry, isExpanded: isExpanded,
                               context: context, expand: expand)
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

/// One message of an agent's run. The run's first has the agent's tile in the avatar column and a header with
/// their name, who it's to and the time. A later one has a header only when who it's to changes. A request you
/// answered fades as design.md's Answering a request says: once your reply is on its way its wash fades to the canvas
/// over 300 ms as `? Needs your reply` gives way to `✓ Replied`, and its quick replies close up as the fade ends.
private struct AgentEntry: View {
    let agentID: String
    let entry: AgentRunEntry
    let isExpanded: Bool
    let context: TranscriptRow.Context
    let expand: () -> Void

    @Environment(\.reduceMotion) private var reduceMotion

    /// How long an answered request takes to fade.
    static let fade: TimeInterval = 0.3

    var body: some View {
        let answer = context.answering.flatMap { $0.request == entry.message.sequence ? $0 : nil }
        if entry.request != .pending, let replied = answer?.replied, !reduceMotion {
            let end = replied.addingTimeInterval(Self.fade)
            TimelineView(.explicit([end])) { settled in
                if settled.date < end {
                    TimelineView(.periodic(by: .milliseconds(16))) { tick in
                        drawn(fading: min(1, max(0, tick.date.timeIntervalSince(replied) / Self.fade)),
                              chosen: answer?.reply)
                    }
                } else {
                    drawn(fading: nil, chosen: nil)
                }
            }
        } else {
            drawn(fading: nil, chosen: answer?.reply)
        }
    }

    /// The entry, still as the request it was `fading` of the way through its fade, with the quick reply `chosen`.
    @ViewBuilder private func drawn(fading: Double?, chosen: Int?) -> some View {
        let agent = ChannelAgent(id: agentID, in: context.agents)
        let isWaiting = entry.request == .pending || fading != nil
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if !context.isCompact {
                    if entry.startsRun {
                        // A request's wash starts on the row under its header, so its avatar heads one row.
                        Tile(agent, theme: context.theme, rows: isWaiting ? 1 : 2)
                            .frame(width: context.avatarColumn, alignment: .leading)
                    }
                    else { Text(" ").frame(width: context.avatarColumn) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    // A bookmarked message gets its header back, so its mark has a line to sit on.
                    if entry.showHeader || context.bookmarks.contains(entry.message.sequence) { header(agent, fading: fading) }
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
                    MessageParts.Request(message: entry.message, text: entry.body, context: context,
                                         chosen: entry.request == .pending || fading != nil ? chosen : nil,
                                         shown: 1 - (fading ?? 0))
                        .frame(maxWidth: TranscriptRow.readingWidth + 1, alignment: .leading)
                }
                HStack(alignment: .top, spacing: 0) {
                    if !context.isCompact { Text(" ").frame(width: context.avatarColumn) }
                    parts
                }
            }
        }
    }

    /// The words, collapsed to five rows when it's coordination that runs past six.
    @ViewBuilder private var content: some View {
        let markdown = Markdown(entry.body, agents: context.agents, theme: context.theme,
                                highlight: context.highlight(entry.message), width: context.textWidth, copies: context.copies)
        if entry.collapsible, !isExpanded, let fold = markdown.fold(at: MessageParts.Collapsed.rows) {
            MessageParts.Collapsed(markdown: markdown.folded(to: fold.shown), fold: fold, context: context, expand: expand)
        } else {
            markdown.frame(maxWidth: TranscriptRow.readingWidth, alignment: .leading)
        }
    }

    /// The message's files and its reactions.
    @ViewBuilder private var parts: some View {
        let message = entry.message
        if let attachments = message.attachments, !attachments.isEmpty {
            MessageParts.Attachments(message: message, attachments: attachments, context: context)
        }
        let reactions = context.reactions(for: message)
        if !reactions.isEmpty { MessageParts.Reactions(message: message, groups: reactions, context: context) }
    }

    /// The header, whose tag cross-fades from `? Needs your reply` to `✓ Replied` while the request is `fading`.
    private func header(_ agent: ChannelAgent, fading: Double?) -> some View {
        let theme = context.theme
        return HStack(spacing: 0) {
            if entry.startsRun, context.isCompact {
                Tile(agent, theme: theme)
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
            if let fading, fading < 0.5 {
                Text("   \(Text("? Needs your reply").bold())").foregroundStyle(theme.waiting).lineLimit(1)
                    .opacity(1 - fading * 2)
            } else if let fading {
                Text("   ✓ Replied").foregroundStyle(theme.secondary).lineLimit(1).opacity(fading * 2 - 1)
            } else if entry.request == .pending {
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
    var wash: Color?
    /// The message once the server has it, whose reactions and bookmark sit beside its time.
    var message: ChannelMessage?
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let reactions = message.map(context.reactions) ?? []
        VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                // A message's wash takes four fifths of the transcript at most, a column inside it at each side.
                Markdown(text, agents: context.agents, theme: theme, highlight: message.flatMap(context.highlight),
                         width: max(1, context.width * 4 / 5 - 2), copies: context.copies)
                    .padding(.horizontal, 1)
                    .background(wash ?? theme.yours).frame(maxWidth: max(1, context.width * 4 / 5), alignment: .trailing)
            }
            if let message, let attachments = message.attachments, !attachments.isEmpty {
                MessageParts.Attachments(message: message, attachments: attachments, context: context)
            }
            // One line ending at the right margin: its reactions, its bookmark, then its time.
            HStack(alignment: .top, spacing: 0) {
                Spacer(minLength: 0)
                if !reactions.isEmpty, let message {
                    MessageParts.Reactions(message: message, groups: reactions, context: context)
                    Text(" ")
                }
                if let message, context.bookmarks.contains(message.sequence) { Text("⚑ ").foregroundStyle(theme.unread) }
                note ?? Text(time).foregroundStyle(theme.secondary)
            }
        }
    }
}

/// A message the outbox holds. Sending says so before its time once it's taken a second, as the Apple apps wait
/// before they say it. One that didn't send is on the not-sent wash, with `! Not sent` and how to retry in place of
/// its time.
private struct Sending: View {
    let message: ChannelOutbox.Message
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let time = context.time(of: message.message)
        switch message.state {
        case .sending:
            // It wakes once, a second after it was sent, on the app's clock.
            TimelineView(.explicit([message.sentAt.addingTimeInterval(1)])) { timeline in
                let isSlow = timeline.date.timeIntervalSince(message.sentAt) >= 1
                YourMessage(text: message.text, time: time,
                            note: Text("\(isSlow ? "Sending  " : "")\(time)").foregroundStyle(theme.secondary),
                            context: context)
            }
        case .notSent:
            let note = Text("\(Text("! Not sent").bold().foregroundStyle(theme.error))  \(Text("r").bold()) retry")
                .foregroundStyle(theme.secondary)
            YourMessage(text: message.text, time: time, note: note, wash: theme.notSent, context: context)
        }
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
            if let group = ChannelArtifactGroup(messages, agents: context.agents) {
                let width = min(TranscriptRow.readingWidth, context.width - max(2, context.avatarColumn))
                VStack(alignment: .leading, spacing: 0) {
                    let lines = Self.lines(of: group, width: width)
                    ForEach(lines.indices, id: \.self) { line in
                        HStack(spacing: 0) {
                            ForEach(lines[line].indices, id: \.self) { index in piece(lines[line][index], of: group) }
                        }
                    }
                }
                .foregroundStyle(theme.secondary)
            } else {
                sentence.foregroundStyle(theme.secondary).frame(maxWidth: TranscriptRow.readingWidth, alignment: .leading)
            }
        }
    }

    /// A piece of an artifact group's sentence: the actor in ink, or a title underlined in the link blue that opens its
    /// artifact in the reader when clicked, as each title on the Mac is a link.
    @ViewBuilder private func piece(_ piece: Piece, of group: ChannelArtifactGroup) -> some View {
        if let title = piece.title {
            let artifact = group.entries[title].artifact
            Text(piece.text).underline().foregroundStyle(context.theme.link).onTapGesture { context.read(artifact) }
                .hoverEffectDisabled()
        } else if piece.isActor {
            Text(piece.text).foregroundStyle(Color.default)
        } else {
            Text(piece.text)
        }
    }

    /// A run of an artifact group's sentence on one line: the actor's name, one title or part of one, or the words
    /// between them.
    struct Piece: Equatable {
        var text: String
        var isActor = false
        /// Which of the group's artifacts it's the title of.
        var title: Int?
    }

    /// The group's sentence in the lines it wraps to at `width`, each cut into pieces where the actor and each title
    /// begin and end, so a title that wraps opens its artifact from either line.
    static func lines(of group: ChannelArtifactGroup, width: Int) -> [[Piece]] {
        let sentence = group.sentence
        func index(_ offset: Int) -> String.Index { String.Index(utf16Offset: offset, in: sentence) }
        var spans: [(range: Range<String.Index>, piece: Piece)] = []
        if sentence.hasPrefix(group.actor) {
            spans.append((sentence.startIndex..<index(group.actor.utf16.count), Piece(text: "", isActor: true)))
        }
        for (title, entry) in group.entries.enumerated() {
            let start = group.titleOffset(at: title)
            spans.append((index(start)..<index(start + entry.artifact.title.utf16.count), Piece(text: "", title: title)))
        }
        return sentence.wrapped(toWidth: max(1, width)).map { line in
            var pieces: [Piece] = []
            var at = line.startIndex
            for span in spans where span.range.upperBound > line.startIndex && span.range.lowerBound < line.endIndex {
                let start = max(span.range.lowerBound, line.startIndex), end = min(span.range.upperBound, line.endIndex)
                if at < start { pieces.append(Piece(text: String(sentence[at..<start]))) }
                pieces.append(Piece(text: String(sentence[start..<end]), isActor: span.piece.isActor, title: span.piece.title))
                at = end
            }
            if at < line.endIndex { pieces.append(Piece(text: String(sentence[at..<line.endIndex]))) }
            return pieces
        }
    }

    /// ToyBoxKit's words for the group, with names and a changed value in ink, and a preview's address underlined in
    /// the link blue.
    private var sentence: Text {
        let ink = Color.default
        let link = context.theme.link
        let contents = messages.compactMap(\.system)
        if contents.allSatisfy({ ["member_joined", "member_left"].contains($0.type) }),
           let membership = ChannelSystemContent.membership(contents, agents: context.agents) {
            return Text("\(membership.prefix)\(Text(membership.names).foregroundStyle(ink))\(membership.suffix)")
        }
        guard let content = contents.first else { return Text("") }
        let sentence = content.rendered(agents: context.agents)
        let label = ChannelSystemContent.label(for: content)
        guard sentence.hasPrefix(label), sentence.count > label.count else { return Text(sentence) }
        let value = Text(String(sentence.dropFirst(label.count)))
        let isLink = content.type == "preview_changed" && content.preview?.url != nil
        return Text("\(label)\(isLink ? value.underline().foregroundStyle(link) : value.foregroundStyle(ink))")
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
            if context.historyError != nil {
                Text("Couldn't load older messages  \(Text("r").bold().foregroundStyle(.default)) retry")
                    .foregroundStyle(theme.secondary)
            } else if context.isLoadingOlder {
                ProgressView().foregroundStyle(theme.secondary)
                Text(" Loading history…").foregroundStyle(theme.secondary)
            } else {
                Text(" ")
            }
            Spacer(minLength: 0)
        }
    }
}

/// What a channel with nothing in it yet says, in the web's words, centered in the transcript under three dots that
/// brighten in turn, one after another, every 1.2 s, and hold still under reduced motion.
private struct EmptyChannel: View {
    let context: TranscriptRow.Context

    @Environment(\.reduceMotion) private var reduceMotion

    var body: some View {
        let theme = context.theme
        VStack(alignment: .center, spacing: 0) {
            TimelineView(.periodic(by: .milliseconds(400))) { timeline in
                let bright = reduceMotion ? nil : Int(timeline.time / .milliseconds(400)) % 3
                Text("\(dot(0, bright))\(" ")\(dot(1, bright))\(" ")\(dot(2, bright))")
            }
            Text(" ")
            Text("Your lead is getting started").bold()
            Text("Send a message or type @ to add a member").foregroundStyle(theme.secondary)
        }
        .frame(maxWidth: .infinity)
        // The dots, a blank row and two lines of words.
        .padding(.top, max(0, (context.height - 4) / 2))
    }

    private func dot(_ index: Int, _ bright: Int?) -> Text {
        Text("•").foregroundStyle(index == bright ? .default : context.theme.secondary)
    }
}

extension Tile {
    /// An agent's tile: their initial on their avatar's fill, or on the Apple apps' cyan without one. A removed
    /// agent's is `×` on the raise in the secondary ink. Their avatar is their mark in a circle of their fill, or
    /// without one their initial in cyan on a circle of it at 15%, as the web draws it.
    init(_ agent: ChannelAgent, theme: Theme, rows: Int = 1) {
        let initial = Self.initial(of: agent.name)
        if agent.deleted == true {
            self.init(initial: "×", fill: theme.raise, ink: theme.secondary,
                      avatar: Avatar(shape: .circle, fill: theme.raise, letter: "×", ink: theme.secondary), rows: rows)
        } else if let avatar = agent.avatar, let fill = Color(hex: avatar.color) {
            let ink = Color(hex: avatar.resolvedInk) ?? .rgb(255, 255, 255)
            self.init(initial: initial, fill: fill, ink: ink,
                      avatar: Avatar(shape: .circle, fill: fill, mark: avatar.mark, ink: ink), rows: rows)
        } else {
            let cyan = Color(hex: Self.channelFill)!
            let letter = Color(hex: theme.isDark ? "#67E8F9" : "#0E7490")!
            self.init(initial: initial, fill: cyan, ink: .rgb(255, 255, 255),
                      avatar: Avatar(shape: .circle, fill: cyan, fillOpacity: 0.15, letter: initial, ink: letter),
                      rows: rows)
        }
    }
}

