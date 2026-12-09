import Foundation
import Observation
import Starling
import ToyBoxKit

extension Overview {
    /// What the overview keeps of its own for the channel on screen: where its cursor is, which parent tasks are
    /// folded, and where it's scrolled, all of which start over with each channel, and whether it's hidden where it
    /// docks or out where it's a drawer.
    @Observable
    final class Model {
        /// The row the cursor is on, which starts on the first row that does something.
        var cursor: Line.ID?
        var disclosure = ChannelTask.Disclosure()
        /// Whether ⌃O hid the overview where it docks, and whether it's out where it's a drawer. Each holds for its
        /// own widths.
        var isHiddenWhenDocked = false
        var isOpenAsDrawer = false
        @ObservationIgnored let scroll = ScrollPosition()
        /// What had the keyboard before the overview took it, which leaving gives it back to.
        @ObservationIgnored private var focusBefore: ToyApp.Focused?

        /// Starts the overview over for a channel just opened.
        func visit(_ target: ChannelTarget) {
            cursor = nil
            menu = nil
            disclosure = ChannelTask.Disclosure()
            scroll.scrollTo(edge: .top)
        }

        /// ⌃O: gives the overview the keyboard, showing it if it was hidden or sliding it out where it's a drawer, or
        /// takes it away again while it has the keyboard. Only one drawer is out at a time.
        func toggle(isDocked: Bool, app: ToyApp) {
            guard app.transcript != nil else { return }
            if app.focus.current == .overview {
                menu = nil
                if isDocked { isHiddenWhenDocked = true }
                leave(app: app)
                return
            }
            focusBefore = app.focus.current
            // The cursor starts on the lead.
            if cursor == nil { cursor = app.transcript?.store.roster.first.map { .agent($0.id) } }
            if isDocked {
                isHiddenWhenDocked = false
            } else {
                isOpenAsDrawer = true
                app.channelList.isOpenAsDrawer = false
            }
            app.focus.current = .overview
        }

        /// Shows the overview with the keyboard and its cursor on a row, as the palette does for an agent or a task.
        func show(_ row: Line.ID, isDocked: Bool, app: ToyApp) {
            if app.focus.current != .overview { toggle(isDocked: isDocked, app: app) }
            cursor = row
            scroll.scrollTo(id: row)
        }

        /// Gives the keyboard back to what had it before, closing the drawer. The channel list's drawer, which the
        /// overview's closed, comes back out if the list had the keyboard.
        func leave(app: ToyApp) {
            isOpenAsDrawer = false
            menu = nil
            let previous = focusBefore ?? .transcript
            focusBefore = nil
            if previous == .channelList || previous == .channelListFilter { app.channelList.isOpenAsDrawer = true }
            if previous == .transcript { app.transcript?.browse() }
            app.focus.current = previous
        }

        /// Closes the drawer, handing the keyboard back without anything more, as Find and the channel list's drawer
        /// do before they take it.
        func closeDrawer(app: ToyApp) {
            guard isOpenAsDrawer else { return }
            isOpenAsDrawer = false
            if app.focus.current == .overview {
                app.focus.current = focusBefore ?? .transcript
                focusBefore = nil
            }
        }

        /// The row whose actions are open in a menu under it, and the one Enter does.
        private(set) var menu: (row: Line.ID, selected: Int)?

        /// ↑↓ or j and k move the cursor through the rows that do something, and Page Up and Page Down scroll by
        /// `page` lines. Enter does what its row does, or opens its actions when it has more than one, and each action's
        /// key does it from the row too. Esc closes the menu, or gives the keyboard back.
        func press(_ key: Key, page: Int, app: ToyApp, copy: @escaping @MainActor (String) -> Void) -> KeyPress.Result {
            let row = cursor ?? Overview.stops(app: app).first
            let actions = row.map { Overview.actions(for: $0, app: app, copy: copy) } ?? []
            if let menu {
                switch key {
                case Key(.down), Key("j"): self.menu?.selected = min(menu.selected + 1, actions.count - 1)
                case Key(.up), Key("k"): self.menu?.selected = max(menu.selected - 1, 0)
                case Key(.enter) where actions.indices.contains(menu.selected): perform(actions[menu.selected], app: app)
                case Key(.escape): self.menu = nil
                default: return perform(key, of: actions, app: app)
                }
                return .handled
            }
            switch key {
            case Key(.down), Key("j"): move(by: 1, app: app)
            case Key(.up), Key("k"): move(by: -1, app: app)
            case Key(.pageDown): scroll.scroll(by: page)
            case Key(.pageUp): scroll.scroll(by: -page)
            case Key(.enter): open(actions, of: row, app: app)
            case Key(.escape): leave(app: app)
            default: return perform(key, of: actions, app: app)
            }
            return .handled
        }

        /// Puts the cursor on a row and does what Enter does there, as a click does.
        func click(_ row: Line.ID, app: ToyApp, copy: @escaping @MainActor (String) -> Void) {
            if app.focus.current != .overview {
                focusBefore = app.focus.current
                app.focus.current = .overview
            }
            cursor = row
            menu = nil
            open(Overview.actions(for: row, app: app, copy: copy), of: row, app: app)
        }

        /// What Enter does on the cursor's row, as the status bar names it: the row's only action, or its actions.
        func enterWord(app: ToyApp) -> String? {
            guard let cursor else { return nil }
            let actions = Overview.actions(for: cursor, app: app, copy: { _ in })
            return actions.count == 1 ? actions[0].word : actions.isEmpty ? nil : "actions"
        }

        private func open(_ actions: [Action], of row: Line.ID?, app: ToyApp) {
            if actions.count == 1 { perform(actions[0], app: app) }
            else if let row, actions.count > 1 { menu = (row, 0) }
        }

        private func perform(_ key: Key, of actions: [Action], app: ToyApp) -> KeyPress.Result {
            guard let action = actions.first(where: { $0.key.count == 1 && Key(Character($0.key)) == key }) else {
                return .ignored
            }
            perform(action, app: app)
            return .handled
        }

        private func perform(_ action: Action, app: ToyApp) {
            menu = nil
            action.perform(app)
        }

        /// Moves the cursor to the next row that does something, or the one before, from wherever it is, even a row
        /// the palette showed that does nothing.
        private func move(by step: Int, app: ToyApp) {
            let rows = Overview.rows(app: app)
            let stops = Set(Overview.stops(app: app))
            let ordered = rows.filter(stops.contains)
            guard !ordered.isEmpty else { return }
            let here = cursor.flatMap(rows.firstIndex) ?? (step > 0 ? -1 : rows.count)
            let next = step > 0 ? rows[(here + 1)...].first(where: stops.contains) ?? ordered.last!
                : rows[..<max(0, here)].last(where: stops.contains) ?? ordered.first!
            cursor = next
            scroll.scrollTo(id: next)
        }

        /// Opens an artifact in the transcript's place, closing the drawer that would cover it.
        func read(_ artifact: ChannelArtifact, app: ToyApp) {
            guard let store = app.transcript?.store else { return }
            closeDrawer(app: app)
            app.reader.open(artifact, in: store, app: app)
        }
    }
}
