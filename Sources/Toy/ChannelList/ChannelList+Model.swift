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
        /// Whether ⌃B hid the list where it docks. Where it's a drawer, `ToyApp.drawer` says whether it's out.
        var isHiddenWhenDocked = false
        var folded: Set<URL> = []
        var openArchives: Set<URL> = []
        @ObservationIgnored let scroll = ScrollPosition()

        /// Enter opens the channel the cursor's on, or folds a server's section, or opens or closes its Archived.
        /// `/` starts a filter, and Esc clears it. The list moves the cursor, without opening anything.
        func press(_ key: Key, sections: [Server], isDrawer: Bool, app: ToyApp) -> KeyPress.Result {
            // While filtering, the cursor stands where the list shows it.
            cursor = ChannelList.cursor(cursor, in: sections, isFiltering: filter != nil)
            switch key {
            case Key(.enter): activate(app: app)
            case Key("/") where filter == nil: startFilter(app: app)
            case Key(.escape) where filter != nil: endFilter(app: app)
            case Key(.escape) where app.composer != nil:
                // Esc leaves the list for the composer, closing it where it's a drawer.
                if isDrawer { app.drawer = nil }
                app.focus.current = .composer
            default: return .ignored
            }
            return .handled
        }

        /// Starts a filter with the keyboard in its field, as `/` and a click on `/ filter` do.
        func startFilter(app: ToyApp) {
            if filter == nil { filter = "" }
            app.focus.current = .channelListFilter
        }

        private func endFilter(app: ToyApp) {
            filter = nil
            app.focus.current = .channelList
            if let cursor { scroll.scrollTo(id: cursor) }
        }

        /// ⌃B: gives a docked list the keyboard, and hides it once it has it, or slides the drawer out and back.
        /// Hiding the list gives the keyboard back to the composer.
        func toggle(isDocked: Bool, app: ToyApp) {
            // Only one drawer is out at a time, so the overview's slides back first.
            if !isDocked && app.drawer == .overview { app.closeDrawer() }
            let hasKeyboard = [.channelList, .channelListFilter].contains(app.focus.current)
            let isShown = isDocked ? !isHiddenWhenDocked : app.drawer == .channelList
            guard isShown, hasKeyboard || !isDocked else {
                if isDocked { isHiddenWhenDocked = false } else { app.drawer = .channelList }
                app.focus.current = filter == nil ? .channelList : .channelListFilter
                return
            }
            if isDocked { isHiddenWhenDocked = true } else { app.drawer = nil }
            if hasKeyboard, app.composer != nil { app.focus.current = .composer }
        }

        /// A click on the status bar's toggle, which only shows or hides the list: a showing list hides, giving the
        /// keyboard it had to the composer, and a hidden docked one shows, leaving the keyboard where it was. As a
        /// drawer it slides in with the keyboard and out again, as ⌃B does, since everything under it is dimmed.
        func showOrHide(isDocked: Bool, app: ToyApp) {
            guard isDocked else { return toggle(isDocked: false, app: app) }
            isHiddenWhenDocked.toggle()
            if isHiddenWhenDocked, [.channelList, .channelListFilter].contains(app.focus.current), app.composer != nil {
                app.focus.current = .composer
            }
        }

        /// Puts the cursor on a channel, which the list brings into view.
        func show(_ target: ChannelTarget) {
            cursor = .channel(target)
        }

        /// Puts the cursor on a line and does what Enter does there, as a click does.
        func click(_ line: Line.ID, app: ToyApp) {
            cursor = line
            activate(app: app)
        }

        /// Opens the channel before or after the open one, in the list's order, wrapping around.
        func openAdjacent(_ direction: ChannelNavigation.Direction, app: ToyApp) {
            let targets = rows(app).map(\.target)
            guard let next = ChannelNavigation.adjacent(in: targets.map(\.identifier), from: app.openChannel?.identifier,
                                                        direction: direction),
                  let target = targets.first(where: { $0.identifier == next }) else { return }
            app.open(target)
        }

        /// Opens the next channel after the open one that needs you: one waiting on you, finished or unread.
        func openNextNeedingYou(app: ToyApp) {
            let rows = rows(app)
            let needing = Set(rows.filter { $0.attention != nil }.map(\.target.identifier))
            guard let next = ChannelNavigation.nextAttention(in: rows.map(\.target.identifier),
                                                             from: app.openChannel?.identifier, attentionIDs: needing),
                  let row = rows.first(where: { $0.target.identifier == next }) else { return }
            app.open(row.target)
        }

        /// The channels the list shows, in its order.
        private func rows(_ app: ToyApp) -> [Row] {
            ChannelList.sections(app.servers, open: app.openChannel, folded: folded, openArchives: openArchives)
                .flatMap { $0.groups ?? [] }.flatMap(\.rows)
        }

        private func activate(app: ToyApp) {
            switch cursor {
            case .channel(let target)?:
                app.open(target)
                if filter != nil { endFilter(app: app) }
                // The channel you open is the one you write in, as in the Apple apps.
                if app.drawer == .channelList { app.drawer = nil }
                app.focus.current = .composer
            case .server(let server)?: folded.formSymmetricDifference([server])
            case .archived(let server)?: openArchives.formSymmetricDifference([server])
            case .placeholder?, .gap?, .space?, nil: break
            }
        }
    }
}
