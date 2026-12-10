import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

/// A waiting channel's request beside its row in the list, answered there without opening the channel, as the Mac's
/// sidebar, the web and the iPhone answer it, through ToyBoxClient's `NeedsYouCards`. It shows only the request's
/// words on the request's wash in a rounded rule border, since the row beside it names the channel, scrolling past 15
/// lines, then its pictures as the transcript draws them, then its quick replies as numbered chips and `r Reply`, or
/// the field Reply turns them into.
struct RequestPopover: View {
    let entry: ChannelWaitingRequest
    let app: ToyApp
    /// The popover's width, its border included.
    let width: Int

    @Environment(\.theme) private var theme

    /// The most rows of the request's words that show at once.
    static let rows = 15

    var body: some View {
        let model = app.channelList.requests
        let cards = model.cards
        let catalog = app.servers.catalogs.first(at: entry.target.serverURL)
        let isConnected = catalog?.connection == .connected
        let inner = max(1, width - 4)
        let markdown = Markdown(entry.markdown, agents: entry.request?.agents ?? [], theme: theme, width: inner,
                                copies: app.copiedCode)
        let total = model.height ?? 0
        let shown = min(max(total, 1), Self.rows)
        let top = min(model.scrolled, max(0, total - shown))
        Panel(width: width, surface: theme.request, marks: Self.marks(top: top, shown: shown, total: total)) {
            Text(" ")
            Viewport([0], id: \.self, top: \.self, offset: top, onMeasure: { _, height in model.measured(height) },
                     onResize: { _ in }, onScroll: { model.scroll(by: $0) }) { _ in markdown }
                .frame(height: shown)
                .padding(.horizontal, 1)
            if let catalog, let message = entry.request?.message, let attachments = message.attachments,
               !attachments.isEmpty {
                Text(" ")
                MessageParts.Attachments(message: message, attachments: attachments, pictures: model.pictures(on: catalog),
                                         theme: theme, width: inner,
                                         view: { model.view(message, at: $0, of: entry, app: app) },
                                         open: { model.open($0, of: entry, app: app) })
                    .padding(.horizontal, 1)
            }
            Text(" ")
            VStack(alignment: .leading, spacing: 0) {
                if cards.replying?.id == entry.id, cards.isLifted {
                    field(cards: cards, model: model, isConnected: isConnected)
                } else {
                    choices(cards: cards, model: model, isConnected: isConnected)
                }
            }
            .padding(.horizontal, 1)
            Text(" ")
        }
        // A click anywhere inside pins it open and gives it the keyboard, which then answers it.
        .onTapGesture { model.pin(app: app) }
        .onHover { model.hoverPopover($0) }
        .onKeyPress { model.press($0, entry: entry, app: app) }
        .focused(app.focus, equals: .request)
        .hoverEffectDisabled()
    }

    /// The border's marks beside the words' first and last rows, a blank row under the top border: `↑` while there's
    /// more above, and `↓` while there's more below.
    static func marks(top: Int, shown: Int, total: Int) -> [Int: String] {
        var marks: [Int: String] = [:]
        if top > 0 { marks[1] = "↑" }
        if top + shown < total { marks[shown] = "↓" }
        return marks
    }

    /// The quick replies as the transcript's numbered chips, then `r Reply`, the one chosen on the selection's fill.
    /// While the request's server isn't connected they wait in the secondary ink and take no clicks.
    private func choices(cards: NeedsYouCards, model: Model, isConnected: Bool) -> some View {
        let replies = entry.request?.message.suggestedReplies ?? []
        let ink = isConnected ? theme.waiting : theme.secondary
        let labels = replies.enumerated().map { index, label in
            Text("\(Text("\(index + 1)").bold().foregroundStyle(ink)) \(Text(label).foregroundStyle(isConnected ? .default : theme.secondary))")
        } + [Text("\(Text("r").bold().foregroundStyle(isConnected ? .default : theme.secondary)) \(Text("Reply").foregroundStyle(isConnected ? .default : theme.secondary))")]
        let widths = replies.enumerated().map { ColumnWidth.of("\($0.offset + 1) \($0.element)") } + [ColumnWidth.of("r Reply")]
        let chosen = model.chosen.flatMap { replies.firstIndex(of: $0) }
        return Chips(labels: labels, widths: widths, width: max(1, width - 4), theme: theme, choose: { index in
            guard isConnected else { return }
            model.pin(app: app)
            if index < replies.count { model.answer(replies[index], to: entry, app: app) } else { model.reply(to: entry, app: app) }
        }, selected: chosen)
    }

    /// The typed reply's field on the raise: `›` in the accent, then who it goes to until you type, one line to five.
    private func field(cards: NeedsYouCards, model: Model, isConnected: Bool) -> some View {
        let accent = theme.accent(app.servers.catalogs.first(at: entry.target.serverURL)?.accentColor)
        return HStack(alignment: .top, spacing: 0) {
            Text("› ").foregroundStyle(accent)
            TextEditor(text: Bindable(cards).words,
                       prompt: Text("Reply to \(entry.requester?.name ?? "the request")").foregroundStyle(theme.secondary))
                .lineLimit(1...5)
        }
        .padding(.horizontal, 1)
        .background(theme.raise)
    }
}

extension RequestPopover {
    /// Which waiting channel's request is open beside the list, and how it opened. Resting the pointer half a second on
    /// a waiting row opens it, and crossing from the row into it within 0.3 s keeps it open, as leaving both for 0.3 s
    /// closes it, as on the Mac. A click inside, or Space on the list's cursor, pins it open with the keyboard. The
    /// pointer's moments are kept on the list's clock, so they follow a test's clock too.
    @Observable
    final class Model {
        /// What the pointer is over: a channel's row, the popover, or neither.
        enum Pointer: Equatable {
            case away
            case row(ChannelTarget)
            case popover
        }

        /// How long the pointer rests on a waiting row before its request opens.
        static let rest: TimeInterval = 0.5
        /// How long the pointer may be off both the row and the popover before the popover closes.
        static let grace: TimeInterval = 0.3
        /// The list's clock keeps whole milliseconds, and arithmetic on dates drifts by far less than one, so each
        /// moment is asked for half a millisecond early and counts as come from then.
        private static let grain: TimeInterval = 0.0005

        private(set) var pointer: Pointer = .away
        /// When the pointer came to where it is, once the list has seen it move.
        private(set) var since: Date?
        @ObservationIgnored private var seen: Pointer = .away
        /// The waiting channel whose request is open.
        private(set) var open: ChannelTarget?
        /// Whether a click inside or Space opened it, so the pointer leaving doesn't close it, and it has the keyboard.
        private(set) var isPinned = false
        /// The quick reply chosen, which takes the selection's fill at once, before the outbox has it.
        private(set) var chosen: String?
        /// The rows of the request's words scrolled past, and how many there are at the popover's width.
        private(set) var scrolled = 0
        private(set) var height: Int?
        /// Each server's pictures, which its requests' pictures load through, by its address.
        @ObservationIgnored private var pictures: [URL: Pictures] = [:]

        /// The channel's draft, which keeps a typed reply left mid-way, which `ToyApp` gives.
        @ObservationIgnored var draft: @MainActor (ChannelStore) -> ComposerDraft = { store in
            ComposerDraft.shared(serverURL: store.api.baseURL, channelID: store.id, imageIsReadable: { _ in true })
        }
        /// The answers' rules, from the Apple apps' Needs You cards, which hold the answer from its start until it's
        /// sent, cancelled or left. A card closes once its answer sends, with no motion of its own here.
        @ObservationIgnored private(set) lazy var cards = NeedsYouCards(
            checks: CardChecks(animate: { _, change in change() }), draft: { [unowned self] in self.draft($0) })

        /// The pointer coming onto a channel's row, or leaving it.
        func hover(_ target: ChannelTarget, _ isOver: Bool) {
            if isOver { pointer = .row(target) } else if pointer == .row(target) { pointer = .away }
        }

        /// The pointer coming onto the popover, or leaving it.
        func hoverPopover(_ isOver: Bool) {
            if isOver { pointer = .popover } else if pointer == .popover { pointer = .away }
        }

        /// What the list's clock watches: where the pointer is, and which of its moments have come.
        func moment(at date: Date) -> Moment {
            let elapsed = since.map { date.timeIntervalSince($0) + Self.grain } ?? 0
            return Moment(pointer: pointer, rested: elapsed >= Self.rest, graced: elapsed >= Self.grace)
        }

        struct Moment: Equatable {
            let pointer: Pointer
            let rested: Bool
            let graced: Bool
        }

        /// The moments the list's clock wakes for: the grace and the rest after the pointer last moved.
        var deadlines: [Date] {
            guard let since, !isPinned else { return [] }
            return [since.addingTimeInterval(Self.grace - Self.grain), since.addingTimeInterval(Self.rest - Self.grain)]
        }

        /// Opens or closes the popover for where the pointer is at `date`, among the `waiting` channels whose request
        /// is known.
        func settle(at date: Date, waiting: Set<ChannelTarget>, app: ToyApp) {
            if pointer != seen {
                seen = pointer
                since = date
            }
            // A request answered, here or anywhere else, or replaced, closes.
            if let open, !waiting.contains(open), cards.replying?.target != open { close(app: app) }
            guard !isPinned, let since else { return }
            let elapsed = date.timeIntervalSince(since) + Self.grain
            switch pointer {
            case .popover: break
            case .row(let target) where target == open: break
            case .row(let target) where waiting.contains(target):
                if elapsed >= Self.rest { show(target) } else if open != nil, elapsed >= Self.grace { close(app: app) }
            case .row, .away:
                if open != nil, elapsed >= Self.grace { close(app: app) }
            }
        }

        /// Opens `target`'s request pinned, with the keyboard, as Space on its row does.
        func pin(_ target: ChannelTarget, app: ToyApp) {
            show(target)
            pin(app: app)
        }

        /// Pins the open popover and gives it the keyboard, as a click inside does.
        func pin(app: ToyApp) {
            guard open != nil else { return }
            isPinned = true
            app.give(.request)
        }

        /// Closes the popover, leaving a typed reply's words in the channel's draft, and gives the keyboard back to the
        /// list if the popover had it.
        func close(app: ToyApp) {
            cards.leave()
            open = nil
            isPinned = false
            chosen = nil
            app.giveBack(from: .request, or: .channelList)
        }

        /// Sends a quick reply as written, which its chip shows chosen at once.
        func answer(_ choice: String, to entry: ChannelWaitingRequest, app: ToyApp) {
            guard let catalog = app.servers.catalogs.first(at: entry.target.serverURL), cards.replying == nil else { return }
            let store = catalog.channel(id: entry.channel.id)
            chosen = choice
            Task { await cards.send(choice, to: entry, on: store) }
        }

        /// Turns the chips into a field for a typed reply.
        func reply(to entry: ChannelWaitingRequest, app: ToyApp) {
            guard let catalog = app.servers.catalogs.first(at: entry.target.serverURL) else { return }
            cards.reply(to: entry, on: catalog.channel(id: entry.channel.id))
        }

        /// The popover's keys while it has the keyboard: a number answers, `r` replies, Enter opens the channel at the
        /// request, ↑ and ↓ scroll, and Esc closes it. While replying, Enter sends and Esc goes back to the chips.
        func press(_ key: Key, entry: ChannelWaitingRequest, app: ToyApp) -> KeyPress.Result {
            if cards.replying?.id == entry.id, cards.isLifted {
                switch key {
                case Key(.enter): Task { await cards.send() }
                case Key(.escape): cards.cancel()
                default: return .ignored
                }
                return .handled
            }
            let replies = entry.request?.message.suggestedReplies ?? []
            // While the request's server isn't connected, its answers wait, as its chips do.
            let isConnected = app.servers.catalogs.first(at: entry.target.serverURL)?.connection == .connected
            switch key {
            case Key(.escape): close(app: app)
            case Key("r") where isConnected: reply(to: entry, app: app)
            case Key(.up): scroll(by: -1)
            case Key(.down): scroll(by: 1)
            case Key(.enter):
                close(app: app)
                app.open(entry.target)
                app.browseRequest()
            case _ where isConnected && key.digit.map { replies.indices.contains($0 - 1) } == true:
                answer(replies[key.digit! - 1], to: entry, app: app)
            default: return .ignored
            }
            return .handled
        }

        /// The popover's keys, as the status bar names them while it has the keyboard: how many quick replies a number
        /// answers, Reply, opening the channel and closing it, or while replying, sending and going back.
        func keys(app: ToyApp) -> [(key: String, word: String)] {
            guard let open, let entry = ChannelList.waiting(app)[open] ?? cards.replying else { return [("⎋", "close")] }
            if cards.replying?.id == entry.id, cards.isLifted { return [("⏎", "send"), ("⎋", "back")] }
            let count = entry.request?.message.suggestedReplies.count ?? 0
            return (count == 0 ? [] : [(count == 1 ? "1" : "1–\(count)", "answer")])
                + [("r", "reply"), ("⏎", "open"), ("⎋", "close")]
        }

        /// The pictures of the requests on `catalog`'s server.
        func pictures(on catalog: ChannelCatalogStore) -> Pictures {
            if let loader = pictures[catalog.api.baseURL] { return loader }
            let loader = Pictures(api: catalog.api)
            pictures[catalog.api.baseURL] = loader
            return loader
        }

        /// Opens the request's channel with its picture at `index` in the viewer over it, as the Mac's popover does.
        func view(_ message: ChannelMessage, at index: Int, of entry: ChannelWaitingRequest, app: ToyApp) {
            close(app: app)
            app.open(entry.target)
            if let transcript = app.transcript { app.viewer.open(message, at: index, in: transcript, app: app) }
        }

        /// Opens the request's channel and a picture's file in Preview, where pictures are files.
        func open(_ attachment: ChannelAttachment, of entry: ChannelWaitingRequest, app: ToyApp) {
            close(app: app)
            app.open(entry.target)
            app.transcript?.open(attachment)
        }

        /// Scrolls the request's words by `rows`, within them.
        func scroll(by rows: Int) {
            let total = height ?? 0
            scrolled = min(max(0, scrolled + rows), max(0, total - RequestPopover.rows))
        }

        /// The request's words measured at the popover's width.
        func measured(_ height: Int) {
            if self.height != height { self.height = height }
        }

        private func show(_ target: ChannelTarget) {
            guard open != target else { return }
            cards.leave()
            open = target
            chosen = nil
            scrolled = 0
            height = nil
        }
    }

    /// Watches the pointer on the list's clock, waking at each of its moments, and opens or closes the popover then,
    /// or as soon as the waiting requests or the answer change.
    struct Clock: View {
        let model: Model
        let waiting: Set<ChannelTarget>
        let app: ToyApp

        var body: some View {
            // Read here, where the clock watches them, since a timeline's content isn't watched.
            let pointer = model.pointer
            let replying = model.cards.replying?.target
            TimelineView(.explicit(model.deadlines)) { context in
                EmptyView().onChange(of: Watched(pointer: pointer, moment: model.moment(at: context.date),
                                                 waiting: waiting, replying: replying), initial: true) {
                    model.settle(at: context.date, waiting: waiting, app: app)
                }
            }
        }

        private struct Watched: Equatable {
            let pointer: Model.Pointer
            let moment: Model.Moment
            let waiting: Set<ChannelTarget>
            let replying: ChannelTarget?
        }
    }
}

private extension Key {
    /// The number a digit key types.
    var digit: Int? {
        guard case .character(let character) = code, modifiers.isEmpty else { return nil }
        return character.wholeNumberValue
    }
}
