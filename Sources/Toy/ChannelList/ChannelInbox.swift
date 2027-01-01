import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

/// A channel's inbox beside its row in the list, so you can read what's for you and reply without opening the channel,
/// as the Mac's sidebar and the web's open theirs: each message for you, oldest first, an open request on its wash with
/// its quick replies, then the channel's own reply, always last. A quiet channel's inbox is its reply alone. No header,
/// since the row beside it names the channel. It's built on ToyBoxClient's `Inbox` and `InboxCards`, from the
/// channel's `inbox`, which its server keeps.
struct ChannelInbox: View {
    let target: ChannelTarget
    let app: ToyApp
    /// Its width, its border included.
    let width: Int

    @Environment(\.theme) private var theme
    @Environment(\.clock) private var clock
    @Environment(\.reduceMotion) private var reduceMotion

    /// The most rows its messages take before they scroll.
    static let rows = 24

    var body: some View {
        let model = app.channelList.inbox
        if let catalog = app.servers.catalogs.first(at: target.serverURL), let inbox = model.inbox(target, app: app) {
            let session = model.cards.composer(for: inbox)
            let messages = model.shown(inbox)
            let isCaughtUp = messages.isEmpty && model.held
            let total = model.total(messages)
            let most = min(max(total, 1), Self.rows)
            let shown = min(model.shown ?? most, most)
            let top = model.top(messages, shown: shown)
            Panel(width: width) {
                Text(" ")
                if !messages.isEmpty {
                    Viewport(model.placed(messages), id: \.message.id, top: \.top, offset: top,
                             onMeasure: { model.measured($0, height: $1) }, onResize: { model.fitted($0.rows) },
                             onScroll: { model.scroll(by: $0, in: messages, shown: shown) }) { placed in
                        VStack(alignment: .leading, spacing: 0) {
                            if !placed.isFirst { Text(" ") }
                            message(placed.message, in: inbox, catalog: catalog)
                                .opacity(model.leaving.contains(placed.message) ? model.fade : 1)
                        }
                    }
                    .frame(minHeight: 1, maxHeight: most)
                    // Where the room under or over the row is short, the messages give up rows first and scroll, so
                    // the reply always shows.
                    .layoutPriority(-1)
                    Text(" ")
                } else if isCaughtUp {
                    // In the middle of the rows the messages held, the upper of the two where they're even, so the reply
                    // stays put.
                    Text("✓ You’re caught up").foregroundStyle(theme.secondary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, (model.heldRows - 1) / 2)
                        .frame(height: model.heldRows, alignment: .top)
                    Text(" ")
                }
                reply(session, inbox: inbox, isConnected: catalog.connection == .connected)
                Text(" ")
            }
            // Marks in the border beside the messages' first and last rows, `↑` while there's more above and `↓` below.
            .overlay(alignment: .topTrailing) {
                if !messages.isEmpty {
                    VStack(spacing: 0) {
                        Spacer().frame(height: 2)
                        if top > 0 { mark("↑") } else { Spacer().frame(height: 1) }
                        Spacer().frame(height: max(0, shown - 2))
                        if top + shown < total { mark("↓") }
                    }
                }
            }
            // A click anywhere inside keeps it open and gives the reply the keyboard.
            .onTapGesture { model.pin(app: app) }
            .hoverEffectDisabled()
            .onKeyPress { model.pressAmongMessages($0, in: inbox, on: catalog, app: app) }
            .focused(app.focus, equals: .inboxMessages)
            // What a read took out fades into the panel, then the rest close up, or the inbox closes if it read the last.
            .task(id: model.reading) {
                guard model.reading != nil else { return }
                for step in 1...Model.fadeSteps {
                    do { try await clock.sleep(for: Model.fadeTime / Model.fadeSteps) } catch { return }
                    model.faded(to: 1 - Double(step) / Double(Model.fadeSteps))
                }
                model.left(app: app)
            }
            .onChange(of: messages.isEmpty ? nil : shown, initial: true) { _, rows in if let rows { model.hold(rows: rows) } }
            .onChange(of: reduceMotion, initial: true) { _, reduces in model.reducesMotion = reduces }
            // A row's check settles on the inbox's clock.
            .task { model.clock = clock }
        }
    }

    /// A mark in the border, in the secondary ink on the panel.
    private func mark(_ glyph: String) -> some View {
        Text(glyph).foregroundStyle(.secondary).background(.fill)
    }

    /// A message for you. An unread one has `•` in bold unread blue in the first column, with its words two columns
    /// in, and a click reads it and every one before it. The lead is the inbox's usual voice, so its words start on the
    /// first line, and a member's first line is their avatar and name in bold, with the words under it. Either way, the
    /// first line ends with the time, and a click on it opens the channel at the message. An open request says it
    /// needs your reply, then sits on the wash with its quick replies. The message the keyboard is on takes the
    /// selection's fill and the accent's bar.
    @ViewBuilder private func message(_ message: ChannelMessage, in inbox: Inbox,
                                      catalog: ChannelCatalogStore) -> some View {
        let model = app.channelList.inbox
        let isBrowsed = model.browsing == message.sequence && app.focus.current == .inboxMessages
        let time = Self.time(of: message, now: app.now(), calendar: app.calendar)
        let inner = max(1, width - 4)
        let lines = HStack(alignment: .top, spacing: 0) {
            Text(isBrowsed ? Glyphs.cursor : " ").foregroundStyle(theme.accent(catalog.accentColor))
            VStack(alignment: .leading, spacing: 0) {
                if message.request == true {
                    request(message, in: inbox, catalog: catalog, time: time, width: inner)
                } else {
                    unread(message, in: inbox, catalog: catalog, time: time, width: inner)
                }
            }
            Text(" ")
        }
        if isBrowsed {
            lines.background(theme.selection)
        } else if message.request == true || model.leaving.contains(message) {
            // A request is answered rather than read, and what a read took out takes no more clicks as it fades.
            lines
        } else {
            // A click reads through it, so it lights under the pointer as what's clicked does.
            lines.onTapGesture { model.read(through: message, in: inbox, on: catalog, app: app) }.hoverEffectDisabled(false)
        }
    }

    /// An unread message: its dot, then the lead's words with the time, or a member's avatar, name and time over them.
    @ViewBuilder private func unread(_ message: ChannelMessage, in inbox: Inbox, catalog: ChannelCatalogStore,
                                     time: String, width: Int) -> some View {
        let dot = Text("• ").bold().foregroundStyle(theme.unread)
        let words = max(1, width - 2)
        if let member = inbox.member(of: message) {
            HStack(spacing: 0) {
                dot
                Tile(member, theme: theme)
                Text(" \(Text(member.name).bold())").lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 1)
                link(time, to: message)
            }
            body(of: message, agents: inbox.agents, catalog: catalog, width: words).padding(.leading, 2)
        } else {
            // The time holds the first line's end, so the words wrap short of it.
            HStack(alignment: .top, spacing: 0) {
                dot
                VStack(alignment: .leading, spacing: 0) {
                    body(of: message, agents: inbox.agents, catalog: catalog, width: max(1, words - 1 - ColumnWidth.of(time)))
                }
                Spacer(minLength: 1)
                link(time, to: message)
            }
        }
    }

    /// An open request: `? Needs your reply` and the time, then its words and pictures on the wash with its amber edge,
    /// and its quick replies as the transcript's numbered chips.
    @ViewBuilder private func request(_ message: ChannelMessage, in inbox: Inbox,
                                      catalog: ChannelCatalogStore, time: String, width: Int) -> some View {
        let model = app.channelList.inbox
        let isConnected = catalog.connection == .connected
        let quickReplies = QuickReplies(inbox.channel.requests)
        let inner = max(1, width - 3)
        HStack(spacing: 0) {
            Text("? Needs your reply").bold().foregroundStyle(theme.waiting).lineLimit(1)
            Spacer(minLength: 1)
            link(time, to: message)
        }
        VStack(alignment: .leading, spacing: 0) {
            Text(" ")
            body(of: message, agents: inbox.agents, catalog: catalog, width: inner)
            if !message.suggestedReplies.isEmpty {
                Text(" ")
                MessageParts.QuickReplyChips(request: message, quickReplies: quickReplies, theme: theme,
                                             isConnected: isConnected,
                                             selected: model.chosen.flatMap { $0.request == message.sequence ? $0.index : nil },
                                             choose: { model.choose($0, in: inbox, on: catalog, app: app) })
            }
            Text(" ")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
        .padding(.trailing, 1)
        .background(theme.request)
        .overlay(alignment: .leading) { Bar("▎").foregroundStyle(theme.requestEdge) }
    }

    /// A message's words, then its pictures and files, narrowed to `width`.
    @ViewBuilder private func body(of message: ChannelMessage, agents: [ChannelAgent], catalog: ChannelCatalogStore,
                                   width: Int) -> some View {
        let model = app.channelList.inbox
        Markdown(message.text, agents: agents, theme: theme, width: width, copies: app.copiedCode)
        if let attachments = message.attachments, !attachments.isEmpty {
            MessageParts.Attachments(message: message, attachments: attachments, pictures: model.pictures(on: catalog),
                                     theme: theme, width: width,
                                     view: { model.view(message, at: $0, of: target, app: app) },
                                     open: { model.open($0, of: target, app: app) })
        }
    }

    /// A message's time, as the list tells it.
    static func time(of message: ChannelMessage, now: Date, calendar: Calendar) -> String {
        (try? Date(message.timestamp, strategy: .iso8601))
            .map { ChannelActivityTime.label(for: $0, now: now, calendar: calendar) } ?? ""
    }

    /// The time in the secondary ink, which a click opens the channel at the message with, as the web's does.
    private func link(_ time: String, to message: ChannelMessage) -> some View {
        Text(time).foregroundStyle(theme.secondary, hovered: .default).lineLimit(1)
            .onTapGesture { app.channelList.inbox.openChannel(target, at: message.sequence, app: app) }
            .hoverEffectDisabled(false)
    }

    /// The channel's own reply, a well of the canvas's color as wide as the panel's content, from one line to five,
    /// with `›` in the accent while it has the keyboard. It's the channel's draft, so what you type is in its composer
    /// too. Until you type it names who it reaches, in the Mac's words. While the server isn't connected it waits in the
    /// secondary ink.
    private func reply(_ session: ChannelComposerSession, inbox: Inbox, isConnected: Bool) -> some View {
        let model = app.channelList.inbox
        let catalog = app.servers.catalogs.first(at: target.serverURL)
        let hasKeyboard = app.focus.current == .inbox
        let prompt = inbox.prompt.text
        return HStack(alignment: .top, spacing: 0) {
            Text(" \(Text("›").bold().foregroundStyle(hasKeyboard ? theme.accent(catalog?.accentColor) : theme.secondary)) ")
            TextField("Reply", text: Bindable(session.draft).text, selection: Bindable(model).selection,
                      prompt: Text(prompt).foregroundStyle(theme.secondary), axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .foregroundStyle(isConnected ? .default : theme.secondary)
                // Its keys come before the field's, so a number picks a quick reply rather than typing.
                .onKeyPress { key in
                    guard let catalog else { return .ignored }
                    return model.pressInReply(key, session: session, in: inbox, on: catalog, app: app)
                }
                .focused(app.focus, equals: .inbox)
            Text(" ")
        }
        .background(.default)
        .padding(.horizontal, 1)
    }
}

extension ChannelInbox {
    /// Which channel's inbox is open beside the list, and how you're reading it. The pointer resting on a row opens
    /// it, as Starling's popover presents on hover, and Space on the list's cursor, or a click inside, gives its reply
    /// the keyboard, which keeps it open until it's sent or closed. ↑ from an empty reply moves among its messages.
    @Observable
    final class Model {
        /// The message the keyboard is on among the messages, by its sequence.
        private(set) var browsing: Int?
        /// The quick reply chosen, which takes the selection's fill at once, before the outbox has it.
        private(set) var chosen: QuickReplies.Choice?
        /// The messages a read took out of the inbox, while they fade before the rest close up, how much of them is
        /// left, and the read they left with.
        private(set) var leaving: [ChannelMessage] = []
        private(set) var fade = 1.0
        private(set) var reading: UUID?
        /// Whether the read took the last of it with the reply empty, so the inbox closes as its fade ends.
        @ObservationIgnored private var readsEmpty = false
        /// Whether the open inbox has shown a message, so emptying it other than by reading it says you're caught up,
        /// and the rows its messages took, which saying so holds.
        private(set) var held = false
        private(set) var heldRows = 1
        /// The rows of messages scrolled past, once the wheel or the keyboard has moved them, each message's height at
        /// the inbox's width, and how many rows show.
        private(set) var scrolled: Int?
        private(set) var heights: [String: Int] = [:]
        private(set) var shown: Int?
        /// What's selected in the reply, or where its cursor is.
        var selection: TextSelection?
        /// Whether motion is reduced, so what a read took out goes at once.
        @ObservationIgnored var reducesMotion = false
        /// The clock the inbox runs on, which a row's check settles by.
        @ObservationIgnored var clock: AppClock?
        /// Each server's pictures, which its messages' pictures load through, by its address.
        @ObservationIgnored private var pictures: [URL: Pictures] = [:]

        /// How long what a read took out fades, and in how many steps.
        static let fadeTime = Duration.milliseconds(200)
        static let fadeSteps = 10

        /// The channel's draft, which the reply edits, which `ToyApp` gives.
        @ObservationIgnored var draft: @MainActor (ChannelStore) -> ComposerDraft = { store in
            ComposerDraft.shared(serverURL: store.api.baseURL, channelID: store.id, imageIsReadable: { _ in true })
        }
        /// The rows' done checks, which a row wears once its reply sends, and settles 2 seconds on.
        @ObservationIgnored private(set) lazy var checks = CardChecks(animate: { _, change, done in change(); done() },
                                                                      pause: { [weak self] in await self?.pause($0) })
        /// The inbox's rules, from the Apple apps' inbox cards: which row's inbox is open, its reply on the channel's
        /// draft, and whether it's sending. An inbox closes once its reply sends, with no motion of its own here.
        @ObservationIgnored private(set) lazy var cards = InboxCards(checks: checks, draft: { [unowned self] in self.draft($0) },
                                                                     announce: { _ in })

        /// The channel whose inbox is open.
        var open: ChannelTarget? { cards.opened }

        /// The channel's inbox as its row shows it, from its own store while it's open.
        func inbox(_ target: ChannelTarget, app: ToyApp) -> Inbox? {
            guard let catalog = app.servers.catalogs.first(at: target.serverURL),
                  let listed = catalog.channels.first(where: { $0.id == target.channelID }) else { return nil }
            return ChannelListing(catalog: catalog, openChannelIDs: catalog.openChannelIDs(app.openChannel)).inbox(listed)
        }

        /// The inbox's messages, and those a read is taking out while they fade, oldest first.
        func shown(_ inbox: Inbox) -> [ChannelMessage] {
            guard !leaving.isEmpty else { return inbox.messages }
            let kept = Set(inbox.messages.map(\.id))
            return (inbox.messages + leaving.filter { !kept.contains($0.id) }).sorted { $0.sequence < $1.sequence }
        }

        /// A message where it starts in the inbox's rows, a blank row between each.
        struct Placed {
            let message: ChannelMessage
            let top: Int
            let isFirst: Bool
        }

        func placed(_ messages: [ChannelMessage]) -> [Placed] {
            var top = 0
            return messages.enumerated().map { index, message in
                defer { top += heights[message.id] ?? 1 }
                return Placed(message: message, top: top, isFirst: index == 0)
            }
        }

        /// The rows the messages take.
        func total(_ messages: [ChannelMessage]) -> Int {
            messages.reduce(0) { $0 + (heights[$1.id] ?? 1) }
        }

        /// Opens `target`'s inbox with its reply's keyboard, as Space on its row does.
        func pin(_ target: ChannelTarget, app: ToyApp) {
            show(target)
            pin(app: app)
        }

        /// Gives the open inbox's reply the keyboard, as a click inside does.
        func pin(app: ToyApp) {
            guard open != nil else { return }
            if app.focus.current == .inboxMessages { app.focus.current = .inbox }
            app.give(.inbox)
        }

        /// Opens `target`'s inbox in place of any other, from its top, with nothing chosen. Opening reads nothing.
        func show(_ target: ChannelTarget) {
            guard open != target else { return }
            cards.leave()
            cards.open(target)
            reset()
        }

        /// Closes the inbox, leaving the reply's words in the channel's draft, and gives the keyboard back to the list
        /// if the inbox had it.
        func close(app: ToyApp) {
            cards.leave()
            reset()
            closed(app: app)
        }

        /// Gives the keyboard back to the list once the inbox has closed, here or as its reply sent.
        func closed(app: ToyApp) {
            if app.focus.current == .inboxMessages { app.focus.current = .inbox }
            app.giveBack(from: .inbox, or: .channelList)
        }

        private func reset() {
            browsing = nil
            chosen = nil
            leaving = []
            reading = nil
            readsEmpty = false
            held = false
            heldRows = 1
            scrolled = nil
            heights = [:]
            shown = nil
            selection = nil
        }

        /// Reads the channel through `message`, which leaves, fading, with every message before it. A request stays
        /// until it's answered. Reading the last of it with the reply empty closes the inbox as the fade ends, as the
        /// Mac's popover closes.
        func read(through message: ChannelMessage, in inbox: Inbox, on catalog: ChannelCatalogStore,
                  app: ToyApp) {
            guard message.request != true else { return }
            let read = inbox.messages.filter { $0.request != true && $0.sequence <= message.sequence }
            readsEmpty = inbox.reading(through: message.sequence).messages.isEmpty
                && !cards.composer(for: inbox).draft.hasContent
            let channelID = inbox.channel.id
            Task { await catalog.markRead(channelID, through: message.sequence) }
            if reducesMotion, readsEmpty { return close(app: app) }
            if !reducesMotion {
                leaving += read.filter { !leaving.contains($0) }
                fade = 1
                reading = UUID()
            }
            // The keyboard goes back to the reply, as a click inside gives it.
            browsing = nil
            pin(app: app)
        }

        /// Follows the fade of what a read took out.
        func faded(to shown: Double) { fade = shown }

        /// Lets what a read took out go, so the rest close up, or closes the inbox if it read the last.
        func left(app: ToyApp) {
            leaving = []
            reading = nil
            fade = 1
            if readsEmpty { close(app: app) }
        }

        /// Keeps the rows the messages took, which saying you're caught up holds once they've gone.
        func hold(rows: Int) {
            held = true
            heldRows = max(1, rows)
        }

        /// Picks a quick reply. While its request is the one open it sends as written, and its chip takes the
        /// selection's fill at once. Otherwise it joins the reply, which takes the keyboard so Enter sends it.
        func choose(_ choice: QuickReplies.Choice, in inbox: Inbox, on catalog: ChannelCatalogStore,
                    app: ToyApp) {
            guard catalog.connection == .connected, cards.opened == inbox.target else { return }
            guard catalog.choiceSends(answering: choice.request, in: inbox.channel.id) else {
                let session = cards.composer(for: inbox)
                session.addToReply(choice.words)
                selection = TextSelection(insertionPoint: session.draft.text.count)
                browsing = nil
                if app.focus.current == .inboxMessages { app.focus.current = .inbox }
                app.give(.inbox)
                return
            }
            chosen = choice
            let cards = cards
            Task { _ = await catalog.choose(choice.words, answering: choice.request, in: inbox.channel.id) { cards.takeReply(from: inbox) } }
        }

        /// Sends the reply, which answers every open request, then closes the inbox, its row wearing the check.
        func send(_ session: ChannelComposerSession, in inbox: Inbox) {
            guard session.canSend(), cards.opened == inbox.target else { return }
            let cards = cards
            Task { await session.send { cards.takeReply(from: inbox) } }
        }

        /// The reply's keys, before its field types: with the reply empty, a number picks a quick reply, ↑ moves into
        /// the messages from the newest, and Enter opens the channel. With words in it, Enter sends. Esc closes it.
        func pressInReply(_ key: Key, session: ChannelComposerSession, in inbox: Inbox,
                          on catalog: ChannelCatalogStore, app: ToyApp) -> KeyPress.Result {
            let isEmpty = !session.draft.hasContent
            switch key {
            case Key(.escape): close(app: app)
            case Key(.enter) where !isEmpty:
                if catalog.connection == .connected { send(session, in: inbox) }
            case Key(.enter): openChannel(inbox.target, app: app)
            case Key(.up) where isEmpty:
                guard let newest = shown(inbox).last(where: { !leaving.contains($0) }) else { return .handled }
                browsing = newest.sequence
                app.focus.current = .inboxMessages
                reveal(newest, in: inbox)
            case _ where isEmpty && key.digit != nil:
                guard let choice = QuickReplies(inbox.channel.requests).choice(for: key) else { return .ignored }
                choose(choice, in: inbox, on: catalog, app: app)
            default: return .ignored
            }
            return .handled
        }

        /// The keys among the messages: ↑ and ↓ move, Enter reads through the one you're on, `o` opens the channel at
        /// it, and Esc, or ↓ past the newest, goes back to the reply.
        func pressAmongMessages(_ key: Key, in inbox: Inbox, on catalog: ChannelCatalogStore,
                                app: ToyApp) -> KeyPress.Result {
            guard app.focus.current == .inboxMessages else { return .ignored }
            let messages = inbox.messages
            let index = messages.firstIndex { $0.sequence == browsing }
            switch key {
            case Key(.up), Key("k"):
                guard let index else { return .handled }
                let above = messages[max(0, index - 1)]
                browsing = above.sequence
                reveal(above, in: inbox)
            case Key(.down), Key("j"):
                guard let index, index + 1 < messages.count else {
                    browsing = nil
                    app.focus.current = .inbox
                    return .handled
                }
                browsing = messages[index + 1].sequence
                reveal(messages[index + 1], in: inbox)
            case Key(.escape):
                browsing = nil
                app.focus.current = .inbox
            case Key(.enter):
                guard let index, messages[index].request != true else { return .handled }
                read(through: messages[index], in: inbox, on: catalog, app: app)
            case Key("o"):
                openChannel(inbox.target, at: index.map { messages[$0].sequence }, app: app)
            // A key with a modifier is the frame's, and the rest do nothing here rather than move the list behind it.
            case _ where key.modifiers.isEmpty: break
            default: return .ignored
            }
            return .handled
        }

        /// Scrolls the messages so all of `message` shows, or as much of it from its top as fits.
        private func reveal(_ message: ChannelMessage, in inbox: Inbox) {
            let messages = shown(inbox)
            guard let index = messages.firstIndex(of: message) else { return }
            let top = messages[..<index].reduce(0) { $0 + (heights[$1.id] ?? 1) }
            let height = heights[message.id] ?? 1
            let rows = shown ?? ChannelInbox.rows
            let current = self.top(messages, shown: rows)
            if top < current { scrolled = top } else if top + height > current + rows { scrolled = max(top, top + height - rows) }
        }

        /// The row of the messages at the inbox's top: where the wheel or the keyboard left it, or until they move it,
        /// where the newest request's quick replies sit just above the reply, or the top with no request open.
        func top(_ messages: [ChannelMessage], shown rows: Int) -> Int {
            let most = max(0, total(messages) - rows)
            if let scrolled { return min(scrolled, most) }
            guard let newest = messages.lastIndex(where: { $0.request == true }) else { return 0 }
            let bottom = messages[...newest].reduce(0) { $0 + (heights[$1.id] ?? 1) }
            return min(max(0, bottom - rows), most)
        }

        /// Opens the channel, at a message where one's given, as Enter and a message's time do.
        func openChannel(_ target: ChannelTarget, at sequence: Int? = nil, app: ToyApp) {
            close(app: app)
            if app.drawer == .channelList { app.drawer = nil }
            app.open(target)
            if let sequence { app.browse(at: sequence) } else { app.focus.current = .composer }
        }

        /// The inbox's keys, as the status bar names them while it has the keyboard.
        func keys(app: ToyApp) -> [(key: String, word: String)] {
            if app.focus.current == .inboxMessages {
                let onMessage = open.flatMap { inbox($0, app: app) }?.messages.first { $0.sequence == browsing }
                    .map { $0.request != true } == true
                return [("↑↓", "move")] + (onMessage ? [("⏎", "read")] : []) + [("o", "open"), ("⎋", "reply")]
            }
            guard let open, let inbox = inbox(open, app: app) else { return [("⎋", "close")] }
            if cards.composer(for: inbox).draft.hasContent {
                return [("⏎", "send"), ("⇧⏎", "new line"), ("⎋", "close")]
            }
            let quickReplies = QuickReplies(inbox.channel.requests)
            return (quickReplies.keys.map { [($0, quickReplies.joins ? "add" : "answer")] } ?? [])
                + (inbox.messages.isEmpty ? [] : [("↑", "messages")]) + [("⏎", "open"), ("⎋", "close")]
        }

        /// The pictures of the messages on `catalog`'s server.
        func pictures(on catalog: ChannelCatalogStore) -> Pictures {
            if let loader = pictures[catalog.api.baseURL] { return loader }
            let loader = Pictures(api: catalog.api)
            pictures[catalog.api.baseURL] = loader
            return loader
        }

        /// Opens the channel with a message's picture at `index` in the viewer over it, as the Mac's popover does.
        func view(_ message: ChannelMessage, at index: Int, of target: ChannelTarget, app: ToyApp) {
            close(app: app)
            app.open(target)
            if let transcript = app.transcript { app.viewer.open(message, at: index, in: transcript, app: app) }
        }

        /// Opens the channel and a picture's file in Preview, where pictures are files.
        func open(_ attachment: ChannelAttachment, of target: ChannelTarget, app: ToyApp) {
            close(app: app)
            app.open(target)
            app.transcript?.open(attachment)
        }

        /// Scrolls the messages by `rows`, within them.
        func scroll(by rows: Int, in messages: [ChannelMessage], shown: Int) {
            scrolled = min(max(0, top(messages, shown: shown) + rows), max(0, total(messages) - shown))
        }

        /// A message measured at the inbox's width.
        func measured(_ id: String, height: Int) {
            if heights[id] != height { heights[id] = height }
        }

        /// The rows the messages have room for.
        func fitted(_ rows: Int) {
            if shown != rows { shown = rows }
        }

        private func pause(_ duration: Duration) async {
            if let clock { try? await clock.sleep(for: duration) } else { try? await Task.sleep(for: duration) }
        }
    }
}
