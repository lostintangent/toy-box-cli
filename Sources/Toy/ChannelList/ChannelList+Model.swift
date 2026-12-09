import Foundation
import Observation
import Starling
import ToyBoxKit

extension ChannelList {
    /// What the list keeps of its own: where its cursor is, what it's filtered by, which sections are folded
    /// and which Archived is open, and where it's scrolled.
    @Observable
    final class Model {
        /// The line the cursor is on, which starts on the open channel.
        var cursor: Line.ID?
        /// The filter being typed, from `/` until Esc or opening a channel.
        var filter: String?
        /// Whether ⌃B hid the list where it docks, and whether it's out where it's a drawer. Each holds for its
        /// own widths. The drawer starts in, since `toy` lands on a channel, and comes out only when there's none.
        var isHiddenWhenDocked = false
        var isOpenAsDrawer = false
        var folded: Set<URL> = []
        var openArchives: Set<URL> = []
        @ObservationIgnored let scroll = ScrollPosition()

        /// ↑↓ or j and k move the cursor without opening anything. Enter opens the channel it's on, or folds
        /// a server's section, or opens or closes its Archived. `/` starts a filter, and Esc clears it.
        func press(_ key: Key, lines: [Line], isDrawer: Bool, app: ToyApp) -> KeyPress.Result {
            // While filtering, the cursor stands on what the lines show it on.
            if filter != nil { cursor = lines.first { $0.hasCursor }?.id ?? cursor }
            switch key {
            case Key(.down), Key("j"): move(by: 1, in: lines)
            case Key(.up), Key("k"): move(by: -1, in: lines)
            case Key(.enter): activate(app: app)
            case Key("/") where filter == nil:
                filter = ""
                app.focus.current = .channelListFilter
            case Key(.escape) where filter != nil: endFilter(app: app)
            case Key(.escape) where app.composer != nil:
                // Esc leaves the list for the composer, closing it where it's a drawer.
                if isDrawer { isOpenAsDrawer = false }
                app.focus.current = .composer
            default: return .ignored
            }
            return .handled
        }

        private func endFilter(app: ToyApp) {
            filter = nil
            app.focus.current = .channelList
            if let cursor { scroll.scrollTo(id: cursor) }
        }

        /// ⌃B: gives a docked list the keyboard, and hides it once it has it, or slides the drawer out and back.
        /// Hiding the list gives the keyboard back to the composer.
        func toggle(isDocked: Bool, app: ToyApp) {
            let hasKeyboard = [.channelList, .channelListFilter].contains(app.focus.current)
            let isShown = isDocked ? !isHiddenWhenDocked : isOpenAsDrawer
            guard isShown, hasKeyboard || !isDocked else {
                if isDocked { isHiddenWhenDocked = false } else { isOpenAsDrawer = true }
                app.focus.current = filter == nil ? .channelList : .channelListFilter
                return
            }
            if isDocked { isHiddenWhenDocked = true } else { isOpenAsDrawer = false }
            if hasKeyboard, app.composer != nil { app.focus.current = .composer }
        }

        /// Puts the cursor on a channel and brings its row into view.
        func show(_ target: ChannelTarget) {
            cursor = .channel(target)
            scroll.scrollTo(id: Line.ID.channel(target))
        }

        /// Opens the channel before or after the open one, in the list's order, wrapping around.
        func openAdjacent(_ direction: ChannelNavigation.Direction, app: ToyApp) {
            let targets = channels(app)
            let ids = targets.map(\.identifier)
            guard let next = ChannelNavigation.adjacent(in: ids, from: app.openChannel?.identifier, direction: direction),
                  let target = targets.first(where: { $0.identifier == next }) else { return }
            app.open(target)
        }

        /// Opens the next channel after the open one that needs you: one waiting on you, finished or unread.
        func openNextNeedingYou(app: ToyApp) {
            let rows = ChannelList.sections(app.servers, open: app.openChannel, folded: folded, openArchives: openArchives)
                .flatMap { $0.groups ?? [] }.flatMap(\.rows)
            let needing = Set(rows.filter { $0.attention != nil }.map(\.target.identifier))
            guard let next = ChannelNavigation.nextAttention(in: rows.map(\.target.identifier),
                                                             from: app.openChannel?.identifier, attentionIDs: needing),
                  let row = rows.first(where: { $0.target.identifier == next }) else { return }
            app.open(row.target)
        }

        /// The channels the list shows, in its order.
        private func channels(_ app: ToyApp) -> [ChannelTarget] {
            ChannelList.sections(app.servers, open: app.openChannel, folded: folded, openArchives: openArchives)
                .flatMap { $0.groups ?? [] }.flatMap(\.rows).map(\.target)
        }

        private func move(by step: Int, in lines: [Line]) {
            let stops = lines.filter(\.holdsCursor).map(\.id)
            guard !stops.isEmpty else { return }
            let index = cursor.flatMap(stops.firstIndex) ?? (step > 0 ? -1 : stops.count)
            let next = stops[min(max(index + step, 0), stops.count - 1)]
            cursor = next
            scroll.scrollTo(id: next)
        }

        private func activate(app: ToyApp) {
            switch cursor {
            case .channel(let target)?:
                app.open(target)
                if filter != nil { endFilter(app: app) }
                // The channel you open is the one you write in, as in the Apple apps.
                isOpenAsDrawer = false
                app.focus.current = .composer
            case .server(let server)?: folded.formSymmetricDifference([server])
            case .archived(let server)?: openArchives.formSymmetricDifference([server])
            case .group?, .placeholder?, .gap?, nil: break
            }
        }
    }
}
