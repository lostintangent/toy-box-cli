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
        /// Moves with every change to what the transcript draws, which is all a view observes of it.
        private(set) var version = 0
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
        @ObservationIgnored private var isStale = true
        /// All the channel's messages, or only yours: yours, the agents' to you and your bookmarks. F2 switches.
        @ObservationIgnored private(set) var filter = TranscriptFilter.all
        /// The filter the rows were last built with, so switching keeps the reader's place as the apps do.
        @ObservationIgnored private var builtFilter = TranscriptFilter.all
        /// The message you're on while browsing, by its row's ID.
        @ObservationIgnored private(set) var selected: String?
        /// The collapsed messages you've shown whole.
        @ObservationIgnored private var expanded: Set<String> = []
        /// Whether the selected message's actions are open under it.
        @ObservationIgnored private var showsActions = false
        /// The action in the open menu that Enter does.
        @ObservationIgnored private var menuIndex = 0
        /// The time that times on screen are told from, which tests set.
        @ObservationIgnored let now: () -> Date
        @ObservationIgnored private let builder = TranscriptRowBuilder()
        @ObservationIgnored private var visit = TranscriptVisit()
        @ObservationIgnored private var observing: Task<Void, Never>?

        init(store: ChannelStore, now: @escaping () -> Date) {
            self.store = store
            self.now = now
            place.bottomPadding = 1
            observing = Task { [weak self] in await self?.observe() }
        }

        isolated deinit { observing?.cancel() }

        /// Follows the store: its rows as they change, the landing once it connects, and reading through the newest
        /// message while it shows.
        private func observe() async {
            let store = store
            let changes = Observations {
                (store.messages, store.roster, store.sending.map(\.id), store.unreadAfter, store.bookmarks,
                 store.isLoaded, store.phase, store.hasOlderMessages, store.isLoadingOlder, store.historyError,
                 store.state?.channel.latestSequence)
            }
            for await _ in changes {
                guard !Task.isCancelled else { return }
                isStale = true
                land()
                read()
                version += 1
            }
        }

        /// Brings the rows and their places up to date before a frame draws them.
        func prepare() {
            guard isStale else { return }
            isStale = false
            rebuild()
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
            guard inputs != builtInputs else { return }
            builtInputs = inputs
            let built = builder.rows(inputs.messages, lead: lead, members: Array(store.roster.dropFirst()),
                                     unreadAfter: unreadAfter, filter: filter, bookmarks: inputs.bookmarks)
            let items = TranscriptItem.items(built)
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

        /// The actions open for the message you're on: under it, or above it when there's no room below.
        func menu() -> Menu? {
            guard showsActions, let index = selected.flatMap({ rowIndexes[$0] }), place.items.indices.contains(index)
            else { return nil }
            let actions = actions(for: rows[index])
            guard !actions.isEmpty else { return nil }
            let frame = place.items[index].frame
            let top = place.contentOffset.y
            let height = actions.count + Menu.borders
            let below = Int(frame.maxY - top) - (rows[index].gapBelow >= TranscriptSpacing.entry ? 1 : 0)
            let above = Int(frame.minY - top) - height
            return Menu(actions: actions, selected: min(menuIndex, actions.count - 1),
                        top: below + height <= Int(place.visibleSize.height) || above < 0 ? below : above)
        }

        // MARK: Browsing

        /// Starts browsing on the newest message.
        func browse() {
            guard selected == nil else { return }
            select(rows.last { Self.isMessage($0) }?.id)
        }

        func stopBrowsing() {
            selected = nil
            showsActions = false
            changed()
        }

        /// j and k, or the arrows, move by message. Enter opens what you can do with the one you're on, where they move
        /// instead and Enter does the one you're on. Each action's key does it, open or not, and Esc closes them.
        func press(_ key: Key) -> KeyPress.Result {
            let row = selected.flatMap { rowIndexes[$0] }.map { rows[$0] }
            let actions = row.map(actions(for:)) ?? []
            if showsActions, let row {
                switch key {
                case Key(.escape): showsActions = false
                case Key("j"), Key(.down): menuIndex = min(menuIndex + 1, actions.count - 1)
                case Key("k"), Key(.up): menuIndex = max(menuIndex - 1, 0)
                case Key(.enter) where actions.indices.contains(menuIndex): perform(actions[menuIndex], on: row)
                default:
                    guard let action = actions.first(where: { $0.key == key }) else { return .ignored }
                    perform(action, on: row)
                }
                changed()
                return .handled
            }
            switch key {
            case Key("j"), Key(.down): move(by: 1)
            case Key("k"), Key(.up): move(by: -1)
            case Key(.enter):
                showsActions = !actions.isEmpty
                menuIndex = 0
                changed()
            default:
                guard let row, let action = actions.first(where: { $0.key == key && $0.key != Key(.enter) }) else {
                    return .ignored
                }
                perform(action, on: row)
            }
            return .handled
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

        /// What you can do with a message: show all of a collapsed one, and bookmark it or remove its bookmark.
        func actions(for row: TranscriptListRow) -> [Action] {
            guard case .item(let item) = row.content, let message = item.messages.last else { return [] }
            var actions: [Action] = []
            let columns = Int(place.visibleSize.width)
            let width = min(TranscriptRow.readingWidth, columns - (columns < 70 ? 2 : 8))
            if case .agent(_, let entry) = item.content, entry.collapsible, !expanded.contains(row.id),
               MessageParts.Collapsed.lines(of: entry.body, width: width) != nil {
                actions.append(Action(key: Key(.enter), label: "⏎", title: "Show all", kind: .showAll))
            }
            let isBookmarked = store.bookmarks.contains(message.sequence)
            if item.bookmarkable {
                actions.append(Action(key: Key("b"), label: "b", title: isBookmarked ? "Remove Bookmark" : "Bookmark",
                                      kind: .bookmark(!isBookmarked, message.sequence)))
            }
            return actions
        }

        private func perform(_ action: Action, on row: TranscriptListRow) {
            switch action.kind {
            case .showAll: expanded.insert(row.id)
            case .bookmark(let bookmarked, let sequence):
                Task { await store.setBookmarked(bookmarked, sequence: sequence) }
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
            filter = filter == .all ? .yours : .all
            isStale = true
            changed()
        }

        /// The model changed what the transcript draws.
        private func changed() { version += 1 }

        /// Lands a waiting jump once its row is in and the size is known.
        private func settle() {
            guard place.intent != nil, place.visibleSize.height > 0 else { return }
            _ = place.resolveIntent()
            if !hasLanded, place.intent == nil, landing != nil { hasLanded = true }
        }

        /// Where the transcript lands, once it's connected: New's divider when the channel has unread messages in
        /// its loaded page, and otherwise the end.
        @ObservationIgnored private var landing: String??

        private func land() {
            guard landing == nil, store.isLoaded, store.phase.isConnected, let lead = store.roster.first else { return }
            visit.capture(store.unreadAfter)
            let built = builder.rows(store.messages, lead: lead, members: Array(store.roster.dropFirst()),
                                     unreadAfter: visit.unreadAfter(in: store), filter: filter, bookmarks: store.bookmarks)
            let opening = TranscriptLanding.opening(unreadAfter: visit.unreadAfter(in: store), rows: built)
            let divider = opening.flatMap { opening in TranscriptItem.items(built).first { $0.id == opening.rowID } }
            landing = .some(divider.map { "divider-\($0.id)" })
            place.open(at: landing ?? nil)
            isStale = true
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

        /// Reading the open channel through its newest message, as the Apple apps do while it's on screen.
        private func read() {
            let read = TranscriptRead(latestSequence: store.state?.channel.latestSequence, isLooking: hasLanded,
                                      isConnected: store.phase.isConnected)
            guard let sequence = read.sequence, sequence > (store.state?.channel.seenThrough ?? 0) else { return }
            _ = visit.read(through: sequence, in: store)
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
