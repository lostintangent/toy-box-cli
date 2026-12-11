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
        /// The waiting channel's request open beside the list.
        let requests = RequestPopover.Model()
        /// The channel whose menu a right-click opened.
        var menu: ChannelTarget?

        /// Enter opens the channel the cursor's on, or folds a server's section, or opens or closes its Archived.
        /// `/` starts a filter, and Esc clears it. The list moves the cursor, without opening anything.
        func press(_ key: Key, sections: [Server], isDrawer: Bool, app: ToyApp) -> KeyPress.Result {
            // While filtering, the cursor stands where the list shows it.
            cursor = ChannelList.cursor(cursor, in: sections, isFiltering: filter != nil)
            switch key {
            case Key(.enter): activate(app: app)
            case Key(" ") where filter == nil:
                // Space opens the request of the waiting channel the cursor's on, pinned, as Space previews in Finder.
                guard case .channel(let target)? = cursor, ChannelList.waiting(app)[target] != nil else { return .ignored }
                requests.pin(target, app: app)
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

        /// ⌃B, or a click on the status bar's toggle, shows or hides the list. Docked, it hides, giving the keyboard it
        /// had to the composer, or shows and leaves the keyboard where it was. As a drawer it slides in with the
        /// keyboard, since everything under it is dimmed, and out again. Only one drawer is out at a time.
        func showOrHide(isDocked: Bool, app: ToyApp) {
            let hasKeyboard = [.channelList, .channelListFilter].contains(app.focus.current)
            if isDocked {
                isHiddenWhenDocked.toggle()
                guard isHiddenWhenDocked else { return }
            } else if app.drawer == .channelList {
                app.drawer = nil
            } else {
                if app.drawer == .overview { app.closeDrawer() }
                app.drawer = .channelList
                app.focus.current = filter == nil ? .channelList : .channelListFilter
                return
            }
            if hasKeyboard, app.composer != nil { app.focus.current = .composer }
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

        /// Whether the cursor is on a waiting channel whose request Space opens beside the list.
        func answers(app: ToyApp) -> Bool {
            guard case .channel(let target)? = cursor else { return false }
            return ChannelList.waiting(app)[target] != nil
        }

        /// What Enter does on the cursor's line, as the status bar names it: opens a channel, or folds or opens a
        /// server's section or its Archived row, the Mac's Hide and Show.
        func enterWord(app: ToyApp) -> String {
            let sections = ChannelList.sections(app.servers, open: app.openChannel, filter: filter ?? "", folded: folded,
                                                openArchives: openArchives)
            return switch ChannelList.cursor(cursor, in: sections, isFiltering: filter != nil) {
            case .server(let server)?: folded.contains(server) ? "show" : "hide"
            case .archived(let server)?: openArchives.contains(server) ? "hide" : "show"
            default: "open"
            }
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
