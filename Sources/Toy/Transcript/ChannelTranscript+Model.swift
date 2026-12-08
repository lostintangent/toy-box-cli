import Foundation
import Observation
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

extension ChannelTranscript {
    /// The open channel's transcript: its rows as the Apple apps build them, and where the reader is in them,
    /// kept by TranscriptKit's `Transcript` with the apps' rules for landing, following and holding a place.
    @Observable
    final class Model {
        let store: ChannelStore
        /// The list's rows: dividers, messages, system lines, messages on their way and the paging row.
        private(set) var rows: [TranscriptListRow] = []
        /// Each row by its ID, for the views and for find.
        private(set) var rowsByID: [String: TranscriptListRow] = [:]
        /// Where each row sits and where the reader is, in rows of the terminal.
        private(set) var place = Transcript<String>()
        /// Whether the transcript has landed where the channel opens, which it shows nothing before.
        private(set) var hasLanded = false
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

        /// Follows the store: its rows as they change, the landing once it connects, the page before the oldest
        /// while the reader is near the top, and reading through the newest message while it shows. It writes to
        /// `place` only when something changes, since every write is a change its readers see.
        private func observe() async {
            let store = store
            let changes = Observations {
                (store.messages, store.roster, store.sending.map(\.id), store.unreadAfter, store.bookmarks,
                 store.isLoaded, store.phase, store.hasOlderMessages, store.isLoadingOlder, store.historyError,
                 store.state?.channel.latestSequence)
            }
            for await _ in changes {
                guard !Task.isCancelled else { return }
                rebuild()
                land()
                loadOlderIfWanted()
                read()
            }
        }

        private func rebuild() {
            guard let lead = store.roster.first else { return }
            let built = builder.rows(store.messages, lead: lead, members: Array(store.roster.dropFirst()),
                                     unreadAfter: visit.unreadAfter(in: store), bookmarks: store.bookmarks)
            let items = TranscriptItem.items(built)
            let sending = store.sending
            let dividers = TranscriptRowBuilder.pendingDividers(sending.map(\.message), after: items.last?.messages.last,
                                                                roster: store.roster)
            let rows = TranscriptListRow.rows(items, sending: sending.map { ($0.id, dividers[$0.id.uuidString]) },
                                              showsOlderHistory: store.hasOlderMessages)
            guard rows != self.rows else { return }
            self.rows = rows
            rowsByID = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            place.apply(rows.map { Transcript.Item(id: $0.id, estimatedHeight: Self.estimatedHeight(of: $0),
                                                   holdsPlace: $0.holdsPlace) })
            settle()
        }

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
                                     unreadAfter: visit.unreadAfter(in: store), bookmarks: store.bookmarks)
            let opening = TranscriptLanding.opening(unreadAfter: visit.unreadAfter(in: store), rows: built)
            let divider = opening.flatMap { opening in TranscriptItem.items(built).first { $0.id == opening.rowID } }
            landing = .some(divider.map { "divider-\($0.id)" })
            place.open(at: landing ?? nil)
            settle()
        }

        func loadOlderIfWanted() {
            guard hasLanded, place.wantsEarlierItems, !store.isLoadingOlder, store.hasOlderMessages,
                  store.historyError == nil else { return }
            let first = rows.first { $0.holdsPlace }?.id
            Task { _ = await store.loadOlder(until: { [weak self] in self?.rows.first { $0.holdsPlace }?.id != first }) }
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
        }

        func measure(_ id: String, height: Int) {
            guard let item = place.items.first(where: { $0.id == id }), !item.isMeasured || Int(item.frame.height) != height
            else { return }
            place.updateHeight(CGFloat(height), forItem: id)
            settle()
            loadOlderIfWanted()
        }

        /// Scrolls by `lines`, down for a positive number, no further than either end.
        func scroll(by lines: Int) {
            let end = max(0, place.contentSize.height - place.visibleSize.height)
            let top = min(max(0, place.contentOffset.y + CGFloat(lines)), end)
            guard top != place.contentOffset.y else { return }
            place.didScroll(to: CGPoint(x: 0, y: top), isScrolling: false)
            loadOlderIfWanted()
        }

        /// Scrolls a screen at a time, keeping two rows of the last screen in view.
        func scroll(byPages pages: Int) {
            scroll(by: pages * max(1, Int(place.visibleSize.height) - 2))
        }

        func scrollToEnd() {
            place.scrollToEnd()
            settle()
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
