import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

extension ChannelTranscript {
    /// The open channel's transcript: its rows as the Apple apps build them, and where the reader is in them,
    /// kept by TranscriptKit's `Transcript` with the apps' rules for landing, following and holding a place.
    ///
    /// The rows are built again at most once a frame, however many events a burst brings: a change to the store
    /// only marks them stale and moves `version`, and the view builds them as it draws, through `prepare()`.
    @Observable
    final class Model {
        let store: ChannelStore
        /// Moves with every change to what the transcript draws, which is all the transcript observes of it.
        private(set) var version = 0
        /// Whether who's working is listed above the presence row.
        var showsWorking = false
        /// The list's rows: dividers, messages, system lines, messages on their way and the paging row. Each is at the
        /// same index as its item in `place`.
        @ObservationIgnored private(set) var rows: [TranscriptListRow] = []
        /// The rows' IDs as `place` last took them, so a build that changes only what rows hold doesn't move them.
        @ObservationIgnored private var rowIDs: [String] = []
        /// Each row's index by its ID.
        @ObservationIgnored private var rowIndexes: [String: Int] = [:]
        /// Where each row sits and where the reader is, in rows of the terminal.
        @ObservationIgnored private(set) var place = Transcript<String>()
        /// Whether the transcript has landed where the channel opens, which it shows nothing before.
        @ObservationIgnored private(set) var hasLanded = false
        /// Whether the terminal has focus, which is when you're looking at the transcript, as the Mac's key window is.
        /// A terminal that never says counts as looking.
        @ObservationIgnored private var isLooking = true
        /// The sequence `TranscriptRead` last gave, which reads again only when it changes, as the Apple apps watch it.
        @ObservationIgnored private var readSequence: Int?
        @ObservationIgnored private var isStale = true
        /// What one surface asks of another in the channel, as in the Apple apps: here, All or Yours, which F2 and a
        /// reveal switch, and the reveal Find asks for.
        let interaction = ChannelInteraction(isInspectorPresented: false)
        /// ⌃F's search of the channel, loaded messages first and then its older history.
        let find = TranscriptFind()
        /// The pictures its messages carry.
        let pictures: Pictures
        /// Opens a file `o` loaded, in Preview when it's a picture, which tests watch instead.
        @ObservationIgnored var opens: @MainActor (URL, _ isPicture: Bool) -> Void = Model.open

        /// Opens a picture in Preview and any other file with Quick Look, as the Mac app does.
        private static func open(_ file: URL, isPicture: Bool) {
            let process = Process()
            process.executableURL = URL(filePath: isPicture ? "/usr/bin/open" : "/usr/bin/qlmanage")
            process.arguments = isPicture ? ["-a", "Preview", file.path] : ["-p", file.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
        /// Whether Find has searched older history for 300 ms, after which its spinner shows.
        private(set) var showsSearching = false
        /// The filter the rows were last built with, so switching keeps the reader's place as the apps do.
        @ObservationIgnored private var builtFilter = TranscriptFilter.all
        /// The message you're on while browsing, by its row's ID.
        @ObservationIgnored private(set) var selected: String?
        /// The message you were last on, which ← and → come back to.
        @ObservationIgnored private var lastSelected: String?
        /// The reaction chip whose reactors are open under it, which a click on it, Esc or a click elsewhere closes.
        private(set) var reactors: Reactors?
        /// The quick reply you chose for the waiting request, until it's answered and its fade has run.
        @ObservationIgnored private(set) var answering: Answer?
        /// The collapsed messages you've shown whole.
        @ObservationIgnored private var expanded: Set<String> = []
        /// Whether the selected message's actions are open under it.
        @ObservationIgnored private var showsActions = false
        /// The action in the open menu that Enter does.
        @ObservationIgnored private var menuIndex = 0
        /// The time that times on screen are told from, which tests set.
        @ObservationIgnored let now: () -> Date
        /// The days, time zone and locale that times are written and messages are dated in.
        @ObservationIgnored let calendar: Calendar
        /// The code blocks Copy Code copied, from a click on a block or a message's actions.
        @ObservationIgnored let copiedCode: CopiedCode
        @ObservationIgnored private let builder = TranscriptRowBuilder()
        @ObservationIgnored private var visit = TranscriptVisit()
        @ObservationIgnored private var observing: Task<Void, Never>?
        @ObservationIgnored private let revealer = TranscriptReveal()
        /// Following older history and each match to reveal, while Find is open.
        @ObservationIgnored private var finding: [Task<Void, Never>] = []
        /// Paging back to the open request, until it's in view.
        @ObservationIgnored private var revealingRequest: Task<Void, Never>?
        /// The messages on their way when the store last changed, which tell when you start a post.
        @ObservationIgnored private var sending: [UUID]
        /// Whether the next rows built go to the latest, as a post you start does.
        @ObservationIgnored private var jumpsToLatest = false

        init(store: ChannelStore, now: @escaping () -> Date, calendar: Calendar, copiedCode: CopiedCode) {
            self.store = store
            self.copiedCode = copiedCode
            sending = store.sending.map(\.id)
            pictures = Pictures(api: store.api)
            self.now = now
            self.calendar = calendar
            place.bottomPadding = 1
            observing = Task { [weak self, store, interaction] in
                let changes = Observations {
                    (store.messages, store.roster, store.sending.map(\.id), store.unreadAfter, store.bookmarks,
                     store.isLoaded, store.phase, store.hasOlderMessages, store.isLoadingOlder, store.historyError,
                     store.state?.channel.latestSequence, interaction.messageView)
                }
                // The model is held only while it takes each change, so leaving the channel lets it go, which ends this.
                for await _ in changes {
                    guard let self, !Task.isCancelled else { return }
                    self.storeChanged()
                }
            }
        }

        isolated deinit {
            observing?.cancel()
            revealingRequest?.cancel()
            for task in finding { task.cancel() }
        }

        /// All the channel's messages, or only yours: yours, the agents' to you and your bookmarks.
        var filter: TranscriptFilter { interaction.messageView }

        /// Follows a change to the store: its rows, the landing once it connects, and reading through the newest message
        /// while it shows.
        private func storeChanged() {
            // Your reply has arrived once the request no longer waits on you, and its fade starts.
            if let answer = answering, answer.arrived == nil, store.request?.id != answer.messageID {
                answering?.arrived = now()
            }
            // A post you start goes to the latest, by the rule every client shares.
            if ChannelOutbox.Message.startsPost(in: store.sending, after: sending) { jumpsToLatest = true }
            sending = store.sending.map(\.id)
            isStale = true
            land()
            _ = read()
            if find.isPresented { prepareFind() }
            version += 1
        }

        /// Brings the rows and their places up to date before a frame draws them.
        func prepare() {
            guard isStale else { return }
            isStale = false
            rebuild()
            if jumpsToLatest {
                jumpsToLatest = false
                place.scrollToEnd()
            }
            settle()
            loadOlderIfWanted()
        }

        /// What the rows are built from, so a change to anything else in the store, like an agent's status, builds
        /// nothing. Arrays that share storage compare in constant time, which an unchanged store's do.
        private struct Inputs: Equatable {
            var messages: [ChannelMessage]
            /// The roster's IDs and names, which are all of it the rows tell.
            var roster: [String]
            var unreadAfter: Int?
            var filter: TranscriptFilter
            var bookmarks: [Int]
            var sending: [UUID]
            var showsOlderHistory: Bool
        }

        @ObservationIgnored private var builtInputs: Inputs?

        private func rebuild() {
            guard let lead = store.roster.first else { return }
            let unreadAfter = visit.unreadAfter(in: store)
            let inputs = Inputs(messages: store.messages, roster: store.roster.flatMap { [$0.id, $0.name] },
                                unreadAfter: unreadAfter, filter: filter, bookmarks: store.bookmarks,
                                sending: store.sending.map(\.id), showsOlderHistory: store.hasOlderMessages)
            guard inputs != builtInputs || landsOnBuild else { return }
            builtInputs = inputs
            let built = builder.rows(inputs.messages, lead: lead, members: Array(store.roster.dropFirst()),
                                     unreadAfter: unreadAfter, filter: filter, bookmarks: inputs.bookmarks,
                                     calendar: calendar)
            let items = TranscriptItem.items(built)
            if landsOnBuild {
                landsOnBuild = false
                let opening = TranscriptLanding.opening(unreadAfter: unreadAfter, rows: built)
                let divider = opening.flatMap { opening in items.first { $0.id == opening.rowID } }
                landing = .some(divider.map { "divider-\($0.id)" })
                place.open(at: landing ?? nil)
            }
            let sending = store.sending
            let dividers = TranscriptRowBuilder.pendingDividers(sending.map(\.message), after: items.last?.messages.last,
                                                                roster: store.roster)
            let rows = TranscriptListRow.rows(items, sending: sending.map { ($0.id, dividers[$0.id.uuidString]) },
                                              showsOlderHistory: store.hasOlderMessages)
            self.rows = rows
            let ids = rows.map(\.id)
            guard ids != rowIDs else { return }
            rowIDs = ids
            rowIndexes = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            let placed = rows.map { Transcript.Item(id: $0.id, estimatedHeight: Self.estimatedHeight(of: $0),
                                                    holdsPlace: $0.holdsPlace) }
            if filter == builtFilter { place.apply(placed) } else { place.applyUsingReloadData(placed) }
            builtFilter = filter
        }

        /// The rows that meet the visible band, each with the content row it starts at.
        func shown() -> [Shown] {
            guard hasLanded, place.items.count == rows.count else { return [] }
            let band = CGRect(x: 0, y: place.contentOffset.y, width: place.visibleSize.width,
                              height: place.visibleSize.height)
            let visible = place.items(in: band)
            return visible.indices.map { index in
                let row = rows[index]
                return Shown(row: row, top: Int(place.items[index].frame.minY), isSelected: row.id == selected,
                             isExpanded: expanded.contains(row.id))
            }
        }

        /// The newest message's sequence when you scrolled away from it, which what arrived below is counted from.
        @ObservationIgnored private var leftLatestAt: Int?

        /// While you're scrolled away from the newest message, how many have arrived below since you left it, and
        /// otherwise nil.
        func arrivedBelow() -> Int? {
            guard hasLanded, !place.isAtEnd else {
                leftLatestAt = nil
                return nil
            }
            let mark = leftLatestAt ?? store.messages.last?.sequence ?? 0
            leftLatestAt = mark
            return store.messages.reversed().prefix { $0.sequence > mark }.count
        }

        /// The actions open for the message you're on: under it, or over it when there's no room below. With
        /// `views`, pictures draw, so a message's can be viewed.
        func menu(views: Bool) -> Menu? {
            guard showsActions, let index = selected.flatMap({ rowIndexes[$0] }), place.items.indices.contains(index)
            else { return nil }
            let actions = actions(for: rows[index], views: views)
            guard !actions.isEmpty else { return nil }
            let frame = place.items[index].frame
            let top = place.contentOffset.y
            let visible = Int(place.visibleSize.height)
            let height = actions.count + Menu.borders
            let below = Int(frame.maxY - top) - (rows[index].gapBelow >= TranscriptSpacing.entry ? 1 : 0)
            let above = Int(frame.minY - top)
            let hangsBelow = below + height <= visible || above < height
            return Menu(actions: actions, selected: min(menuIndex, actions.count - 1), edge: hangsBelow ? .bottom : .top,
                        row: min(max(hangsBelow ? below : above, 0), visible))
        }

        /// Closes the open menu, as a click outside it does.
        func closeMenu() {
            showsActions = false
            changed()
        }

        // MARK: Browsing

        /// Starts browsing on the newest message.
        func browse() {
            guard selected == nil else { return }
            select(rows.last { Self.isMessage($0) }?.id)
        }

        /// Browses on the message you were last on, while it's still there, or else the newest, as ← and → come back to
        /// the messages.
        func resumeBrowsing() {
            guard selected == nil else { return }
            guard let last = lastSelected, rowIndexes[last] != nil else { return browse() }
            select(last)
        }

        /// Browses on the open request, as ⌃R and Jump to Input Needed do: paging back to it if it's older than what's
        /// loaded, switching to All if Yours leaves it out, and putting its top a row below the transcript's.
        func browseRequest() {
            guard let sequence = store.requestSequence else { return }
            revealingRequest?.cancel()
            let token = interaction.reveal(sequence: sequence)
            let (revealer, store, interaction) = (revealer, store, interaction)
            revealingRequest = Task { [weak self] in
                _ = await revealer.run(sequence, token: token, store: store, interaction: interaction,
                                       isCurrent: { !Task.isCancelled },
                                       shows: { self?.rowID(of: $0) != nil },
                                       place: { message in
                                           self?.show(message)
                                           self?.select(self?.rowID(of: message))
                                       })
            }
        }

        func stopBrowsing() {
            revealingRequest?.cancel()
            if let selected { lastSelected = selected }
            selected = nil
            showsActions = false
            changed()
        }

        /// j and k, or the arrows, move by message. Enter opens what you can do with the one you're on, where they move
        /// instead and Enter does the one you're on. Each action's key does it, open or not, and Esc closes them.
        /// `view` shows a message's picture in the viewer, and is nil where pictures are files.
        func press(_ key: Key, reply: (ChannelAgent) -> Void, view: ((ChannelMessage, Int) -> Void)?) -> KeyPress.Result {
            let row = selected.flatMap { rowIndexes[$0] }.map { rows[$0] }
            let actions = row.map { self.actions(for: $0, views: view != nil) } ?? []
            if showsActions, let row {
                switch key {
                case Key(.escape): showsActions = false
                // An open menu keeps the keyboard, so ← and → don't leave it.
                case Key(.left), Key(.right), Key("h"), Key("l"): break
                case Key("j"), Key(.down): menuIndex = min(menuIndex + 1, actions.count - 1)
                case Key("k"), Key(.up): menuIndex = max(menuIndex - 1, 0)
                case Key(.enter) where actions.indices.contains(menuIndex):
                    perform(actions[menuIndex], on: row, reply: reply, view: view)
                default:
                    guard let action = actions.first(where: { $0.key == key }) else { return .ignored }
                    perform(action, on: row, reply: reply, view: view)
                }
                changed()
                return .handled
            }
            switch key {
            // ↓ past the newest message goes back to writing, which the frame does with what's left alone.
            case Key(.down) where selected != nil && selected == rows.last(where: Self.isMessage)?.id: return .ignored
            case Key("j"), Key(.down): move(by: 1)
            case Key("k"), Key(.up): move(by: -1)
            case Key("r") where store.historyError != nil && showsOlderHistory: retryOlder()
            case Key(.enter):
                showsActions = !actions.isEmpty
                menuIndex = 0
                changed()
            default:
                guard let row, let action = actions.first(where: { $0.key == key && $0.key != Key(.enter) }) else {
                    return .ignored
                }
                perform(action, on: row, reply: reply, view: view)
            }
            return .handled
        }

        /// Shows a collapsed message whole, as Show All does.
        func expand(_ id: TranscriptListRow.ID) {
            expanded.insert(id)
            changed()
        }

        /// Opens the reactors of a chip, or closes them when they're open already, or with nil, closes any.
        func showReactors(_ chip: Reactors?) {
            reactors = chip == reactors ? nil : chip
        }

        /// Puts the open menu's selection on the action at `index`, as the pointer coming onto it does.
        func selectAction(_ index: Int) {
            guard showsActions, menuIndex != index else { return }
            menuIndex = index
            changed()
        }

        /// Does the open menu's action at `index` for the message you're on, as a click on it does.
        func choose(_ index: Int, reply: (ChannelAgent) -> Void, view: ((ChannelMessage, Int) -> Void)?) {
            guard showsActions, let row = selected.flatMap({ rowIndexes[$0] }).map({ rows[$0] }) else { return }
            let actions = actions(for: row, views: view != nil)
            if actions.indices.contains(index) { perform(actions[index], on: row, reply: reply, view: view) }
        }

        private func move(by step: Int) {
            let messages = rows.filter(Self.isMessage).map(\.id)
            guard !messages.isEmpty else { return }
            let index = selected.flatMap { messages.firstIndex(of: $0) } ?? messages.count
            select(messages[min(max(index + step, 0), messages.count - 1)])
        }

        private func select(_ id: String?) {
            selected = id
            showsActions = false
            if let id, let index = rowIndexes[id], place.items.indices.contains(index) {
                let frame = place.items[index].frame
                let top = place.contentOffset.y
                if frame.minY < top || frame.maxY > top + place.visibleSize.height {
                    place.scrollTo(id, padding: 1)
                    settle()
                }
            }
            changed()
        }

        /// What you can do with a message: show all of a collapsed one, copy it, bookmark it or remove its bookmark,
        /// view its pictures where `views` says they draw, and open its first attachment. One that didn't send can be
        /// sent again, copied or deleted.
        func actions(for row: TranscriptListRow, views: Bool) -> [Action] {
            let copy = { (text: String) in Action(key: Key("c"), label: "c", title: "Copy Message", kind: .copy(text)) }
            if case .sending(let id) = row.content, let message = store.sending.first(where: { $0.id == id }) {
                guard message.state == .notSent else { return [copy(message.text)] }
                return [Action(key: Key("r"), label: "r", title: "Retry", kind: .sendAgain(id)), copy(message.text),
                        Action(key: Key("d"), label: "d", title: "Delete", kind: .withdraw(id), isDestructive: true)]
            }
            guard case .item(let item) = row.content, let message = item.messages.last else { return [] }
            var actions: [Action] = []
            let width = TranscriptRow.textWidth(columns: Int(place.visibleSize.width))
            if case .agent(_, let entry) = item.content, entry.collapsible, !expanded.contains(row.id),
               Markdown.fold(entry.body, width: width, at: MessageParts.Collapsed.rows) != nil {
                actions.append(Action(key: Key(.enter), label: "⏎", title: "Show all", kind: .showAll))
            }
            // Nobody's there to reply to for a removed agent.
            if case .agent(let agentID, _) = item.content {
                let agent = ChannelAgent(id: agentID, in: store.roster)
                if agent.deleted != true {
                    actions.append(Action(key: Key("r"), label: "r", title: "Reply to \(agent.name)", kind: .reply(agent)))
                }
            }
            if item.bookmarkable {
                actions.append(copy(message.text))
                let codes = CopiedCode.codes(in: message.text)
                if !codes.isEmpty {
                    actions.append(Action(key: Key("y"), label: "y", title: "Copy Code", kind: .copyCode(codes)))
                }
            }
            let isBookmarked = store.bookmarks.contains(message.sequence)
            if item.bookmarkable {
                actions.append(Action(key: Key("b"), label: "b", title: isBookmarked ? "Remove Bookmark" : "Bookmark",
                                      kind: .bookmark(!isBookmarked, message.sequence)))
            }
            let pictures = Self.pictures(of: message)
            if views, !pictures.isEmpty {
                actions.append(Action(key: Key("v"), label: "v", title: pictures.count == 1 ? "View Picture" : "View Pictures",
                                      kind: .view(message)))
            }
            if let attachment = message.attachments?.first {
                actions.append(Action(key: Key("o"), label: "o", title: "Open", kind: .open(attachment)))
            }
            return actions
        }

        /// The pictures a message carries, which the viewer pages through.
        static func pictures(of message: ChannelMessage) -> [ChannelAttachment] {
            message.attachments?.filter(\.isPicture) ?? []
        }

        /// Whether the actions of the message you're on are open in a menu, which the status bar follows.
        var showsMenu: Bool {
            _ = version
            return showsActions
        }

        /// Marks the quick reply at `index` as your answer to `request`, whose chip shows it until your reply arrives.
        func choose(_ index: Int, of request: ChannelMessage) {
            answering = Answer(messageID: request.id, reply: index)
            changed()
        }

        /// What you can do with the message you're on, which the status bar names some of, and draws again as you move.
        func selectedActions(views: Bool) -> [Action] {
            _ = version
            return selected.flatMap { rowIndexes[$0] }.map { actions(for: rows[$0], views: views) } ?? []
        }

        /// Opens an attachment once it's loaded: a picture in Preview, and any other file with Quick Look.
        func open(_ attachment: ChannelAttachment) {
            Task {
                guard let file = await pictures.file(attachment) else { return }
                opens(file, attachment.isPicture)
            }
        }

        private func perform(_ action: Action, on row: TranscriptListRow, reply: (ChannelAgent) -> Void,
                             view: ((ChannelMessage, Int) -> Void)?) {
            switch action.kind {
            case .showAll: expanded.insert(row.id)
            case .reply(let agent): reply(agent)
            case .copy(let text): Clipboard.copy(text)
            case .copyCode(let codes): copiedCode.copy(codes)
            case .bookmark(let bookmarked, let sequence):
                Task { await store.setBookmarked(bookmarked, sequence: sequence) }
            case .sendAgain(let id): store.outbox?.sendAgain(id)
            case .withdraw(let id): store.outbox?.withdraw(id)
            case .view(let message): view?(message, 0)
            case .open(let attachment): open(attachment)
            }
            showsActions = false
            changed()
        }

        private static func isMessage(_ row: TranscriptListRow) -> Bool {
            switch row.content {
            case .item(let item): if case .system = item.content { false } else { true }
            case .sending: true
            case .divider, .olderHistory, .empty: false
            }
        }

        /// Switches between All and Yours.
        func switchFilter() {
            interaction.messageView = filter == .all ? .yours : .all
            isStale = true
            changed()
        }

        // MARK: Find

        /// Opens Find on what it last looked for, which its field edits. No message is selected while it's open, so
        /// every match in view can show.
        func startFinding() {
            guard !find.isPresented else { return }
            selected = nil
            showsActions = false
            find.present()
            interaction.isFinding = true
            prepareFind()
            finding = followFind()
            changed()
        }

        /// Closes Find, browsing on its current match's message if it had one, and says whether it did.
        @discardableResult
        func stopFinding() -> Bool {
            let current = find.hasQuery ? find.selectedSequence : nil
            find.close()
            interaction.isFinding = false
            for task in finding { task.cancel() }
            finding = []
            guard let row = current.flatMap({ sequence in row(showing: { $0.sequence == sequence }) }) else {
                changed()
                return false
            }
            select(row.id)
            return true
        }

        /// ↑ and ↓ go to the previous and next match, and Enter to the next.
        func press(inFind key: Key) -> KeyPress.Result {
            switch key {
            case Key(.up): find.move(-1)
            case Key(.down), Key(.enter): find.move(1)
            default: return .ignored
            }
            return .handled
        }

        /// Each query's search through older history, the spinner once a search has run for 300 ms, and each match
        /// Find asks to reveal, until Find closes.
        private func followFind() -> [Task<Void, Never>] {
            let find = find
            return [
                Task { [weak self] in
                    var searching: Task<Void, Never>?
                    // Find's work, as the Apple apps key their search's task on it.
                    for await work in Observations({ (find.work.query, find.work.isPresented, find.work.retry) })
                    where work.1 {
                        searching?.cancel()
                        searching = Task { await self?.searchOlder() }
                    }
                    searching?.cancel()
                },
                Task { [weak self] in
                    for await isSearching in Observations({ find.isSearching }) {
                        if self?.showsSearching == true { self?.showsSearching = false }
                        guard isSearching else { continue }
                        try? await Task.sleep(for: .milliseconds(300))
                        if find.isSearching { self?.showsSearching = true }
                    }
                },
                Task { [weak self] in
                    var revealing: Task<Void, Never>?
                    for await request in Observations({ find.revealRequest?.token }) where request != nil {
                        guard let sequence = find.revealRequest?.sequence else { continue }
                        revealing?.cancel()
                        revealing = Task { await self?.reveal(sequence) }
                    }
                    revealing?.cancel()
                },
            ]
        }

        private func prepareFind() {
            find.prepare(messages: store.messages, agents: store.roster, hasOlder: store.hasOlderMessages)
        }

        private func searchOlder() async {
            prepareFind()
            let store = store
            await find.searchOlder { try await store.api.history(channelId: store.id, before: $0).messages }
        }

        /// Pages back to a match, switches to All if Yours leaves it out, shows it whole, and puts its top a row
        /// below the transcript's.
        private func reveal(_ sequence: Int) async {
            let token = interaction.reveal(sequence: sequence)
            let find = find
            await revealer.run(sequence, token: token, store: store, interaction: interaction,
                             isCurrent: { !Task.isCancelled && find.isPresented && find.revealRequest?.sequence == sequence },
                             shows: { [weak self] in self?.rowID(of: $0) != nil },
                             place: { [weak self] in self?.show($0) })
        }

        private func show(_ message: ChannelMessage) {
            guard let id = rowID(of: message) else { return }
            expanded.insert(id)
            place.scrollTo(id, padding: 1)
            settle()
            changed()
        }

        /// The row that shows a message, once the rows are up to date with the store.
        private func rowID(of message: ChannelMessage) -> String? {
            isStale = true
            prepare()
            return row(showing: { $0.id == message.id })?.id
        }

        /// The row that shows the message `matches` picks out.
        private func row(showing matches: (ChannelMessage) -> Bool) -> TranscriptListRow? {
            rows.first { row in
                guard case .item(let item) = row.content else { return false }
                return item.messages.contains(where: matches)
            }
        }

        /// The model changed what the transcript draws.
        private func changed() { version += 1 }

        /// Lands a waiting jump once its row is in and the size is known. Landing shows what was already there, which
        /// reads it then, rather than at the next change to the store, which may never come.
        private func settle() {
            guard place.intent != nil, place.visibleSize.height > 0 else { return }
            _ = place.resolveIntent()
            if !hasLanded, place.intent == nil, landing != nil {
                hasLanded = true
                _ = read()
            }
        }

        /// Where the transcript lands, once it's connected: New's divider when the channel has unread messages in
        /// its loaded page, and otherwise the end.
        private var landing: String??

        /// Whether the transcript knows where the channel opens, which it learns once its store has connected, and
        /// lands there in the next frame.
        var knowsLanding: Bool { landing != nil }

        /// Whether the next build works out where the transcript lands, from the rows it builds anyway.
        @ObservationIgnored private var landsOnBuild = false

        /// Once the store has connected, builds the rows for the first time with what was unread on arrival, and works
        /// out from them where the channel opens.
        private func land() {
            guard landing == nil, store.isLoaded, store.phase.isConnected, !store.roster.isEmpty else { return }
            visit.capture(store.unreadAfter)
            landsOnBuild = true
            rebuild()
            isStale = true
        }

        /// Whether the paging row is in view, where `r` retries a page that couldn't load.
        private var showsOlderHistory: Bool {
            shown().contains { $0.row.id == TranscriptListRow.olderHistoryID }
        }

        private func retryOlder() {
            Task { await store.loadOlder() }
        }

        func loadOlderIfWanted() {
            guard hasLanded, place.wantsEarlierItems, !store.isLoadingOlder, store.hasOlderMessages,
                  store.historyError == nil else { return }
            let first = rows.first { $0.holdsPlace }?.id
            Task {
                _ = await store.loadOlder(until: { [weak self] in
                    self?.prepare()
                    return self?.rows.first { $0.holdsPlace }?.id != first
                })
            }
        }

        /// Reading the open channel through its newest message, as the Apple apps do while it's on screen and you're
        /// looking: once it lands, as each change arrives, and as you look back. Returns whether New moved.
        private func read() -> Bool {
            let sequence = TranscriptRead(latestSequence: store.state?.channel.latestSequence,
                                          isLooking: hasLanded && isLooking, isConnected: store.phase.isConnected).sequence
            guard sequence != readSequence else { return false }
            readSequence = sequence
            guard let sequence else { return false }
            return visit.read(through: sequence, in: store)
        }

        /// The terminal's focus coming or going. Looking away ends the visit, so what arrives meanwhile stays unread,
        /// and looking back moves New to the first of it and reads it.
        func look(_ isLooking: Bool) {
            guard isLooking != self.isLooking else { return }
            self.isLooking = isLooking
            visit.look(isLooking, hasLanded: hasLanded)
            if read() {
                isStale = true
                changed()
            }
        }

        // MARK: The viewport

        /// The terminal rows the transcript has to show itself in.
        func resize(to size: (columns: Int, rows: Int)) {
            let visible = CGSize(width: size.columns, height: size.rows)
            guard visible != place.visibleSize else { return }
            place.visibleSize = visible
            settle()
            changed()
        }

        func measure(_ id: String, height: Int) {
            guard let index = rowIndexes[id], place.items.indices.contains(index) else { return }
            let item = place.items[index]
            guard !item.isMeasured || Int(item.frame.height) != height else { return }
            place.updateHeight(CGFloat(height), forItem: id)
            settle()
            loadOlderIfWanted()
            changed()
        }

        /// Scrolls by `lines`, down for a positive number, no further than either end.
        func scroll(by lines: Int) {
            let end = max(0, place.contentSize.height - place.visibleSize.height)
            let top = min(max(0, place.contentOffset.y + CGFloat(lines)), end)
            guard top != place.contentOffset.y else { return }
            place.didScroll(to: CGPoint(x: 0, y: top), isScrolling: false)
            loadOlderIfWanted()
            changed()
        }

        /// Scrolls a screen at a time, keeping two rows of the last screen in view.
        func scroll(byPages pages: Int) {
            scroll(by: pages * max(1, Int(place.visibleSize.height) - 2))
        }

        func scrollToEnd() {
            place.scrollToEnd()
            settle()
            changed()
        }

        /// What a row is guessed to take before it's measured.
        private static func estimatedHeight(of row: TranscriptListRow) -> CGFloat {
            switch row.content {
            case .divider, .olderHistory: 2
            case .item, .sending: 4
            case .empty: 2
            }
        }
    }
}
