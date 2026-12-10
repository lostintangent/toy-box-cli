import Foundation
import Observation
import Starling
import ToyBoxKit

extension Overview {
    /// What the overview keeps of its own for the channel on screen: where its cursor is, which parent tasks are
    /// folded, and where it's scrolled, all of which start over with each channel, and which sections are collapsed and
    /// whether it's hidden where it docks, which hold while `toy` runs.
    @Observable
    final class Model {
        /// The row the cursor is on, which starts on the first row that does something.
        var cursor: Line.ID?
        var disclosure = ChannelTask.Disclosure()
        /// Whether ⌃O hid the overview where it docks. Where it's a drawer, `ToyApp.drawer` says whether it's out.
        var isHiddenWhenDocked = false
        /// The sections collapsed to their headings, across channels, until `toy` quits.
        var collapsed: Set<Section> = []
        /// The team member shown whole beside the overview, by their ID.
        var member: String?
        @ObservationIgnored let scroll = ScrollPosition()

        /// Starts the overview over for a channel just opened.
        func visit(_ target: ChannelTarget) {
            cursor = nil
            menu = nil
            member = nil
            disclosure = ChannelTask.Disclosure()
            scroll.scrollTo(edge: .top)
        }

        /// ⌃O, or a click on the status bar's toggle or the channel's name, shows or hides the overview. Docked, it
        /// hides, giving the keyboard it had to the composer, or shows and leaves the keyboard where it was. As a drawer
        /// it slides in with the keyboard, since everything under it is dimmed, and out again.
        func showOrHide(isDocked: Bool, app: ToyApp) {
            guard app.transcript != nil else { return }
            if isDocked {
                isHiddenWhenDocked.toggle()
                guard isHiddenWhenDocked else { return }
            } else if app.drawer != .overview {
                return enter(isDocked: false, app: app)
            }
            if app.drawer == .overview { app.drawer = nil }
            menu = nil
            if app.focus.current == .overview { app.focus.current = .composer }
        }

        /// Gives the overview the keyboard, showing it or sliding it in where it's a drawer, with its cursor where it
        /// last was, or on the lead.
        func enter(isDocked: Bool, app: ToyApp) {
            guard app.transcript != nil else { return }
            if cursor == nil { cursor = app.transcript?.store.roster.first.map { .agent($0.id) } }
            if isDocked {
                isHiddenWhenDocked = false
            } else {
                // Only one drawer is out at a time.
                if app.drawer == .channelList { app.closeDrawer() }
                app.drawer = .overview
            }
            app.give(.overview)
        }

        /// Shows the overview with the keyboard and its cursor on a row, as the palette does for an agent or a task,
        /// opening the row's section first if it's collapsed.
        func show(_ row: Line.ID, isDocked: Bool, app: ToyApp) {
            if app.focus.current != .overview { enter(isDocked: isDocked, app: app) }
            if let section = Self.section(of: row) { collapsed.remove(section) }
            select(row)
        }

        /// The section a row sits in, under its heading.
        static func section(of row: Line.ID) -> Section? {
            switch row {
            case .heading(let section), .empty(let section): section
            case .agent, .addAgent: .team
            case .task: .tasks
            case .artifact: .artifacts
            case .routine: .routines
            case .gap(let row): section(of: row)
            case .top, .purpose, .folder, .preview: nil
            }
        }

        /// Puts the cursor on a row, as the list's keys and a click do, closing the menu of the row it was on.
        func select(_ row: Line.ID?) {
            cursor = row
            menu = nil
            // A member shown whole follows the cursor to the next member at once, as Quick Look follows the
            // selection, and closes once it leaves the team.
            if member != nil {
                if case .agent(let id)? = row { member = id } else { member = nil }
            }
        }

        /// Gives the keyboard back to what had it before, closing the drawer. The channel list's drawer, which the
        /// overview's closed, comes back out if the list had the keyboard, and the messages browse where they were.
        func leave(app: ToyApp) {
            if app.drawer == .overview { app.drawer = nil }
            menu = nil
            if app.giveBack(from: .overview) == .transcript { app.transcript?.resumeBrowsing() }
        }

        /// The row whose actions are open in a menu under it, and the one Enter does.
        private(set) var menu: (row: Line.ID, selected: Int)?

        /// Enter does what the cursor's row does, or opens its actions when it has more than one, and each action's key
        /// does it from the row too. An open menu takes ↑↓ or j and k, and Esc closes it, or else gives the keyboard
        /// back. The list moves the cursor.
        func press(_ key: Key, app: ToyApp) -> KeyPress.Result {
            let actions = cursor.map { Overview.actions(for: $0, app: app) } ?? []
            if let menu {
                switch key {
                case Key(.down), Key("j"): self.menu?.selected = min(menu.selected + 1, actions.count - 1)
                case Key(.up), Key("k"): self.menu?.selected = max(menu.selected - 1, 0)
                case Key(.enter) where actions.indices.contains(menu.selected): perform(actions[menu.selected], app: app)
                case Key(.escape): self.menu = nil
                // An open menu keeps the keyboard, so ← and → don't leave it.
                case Key(.left), Key(.right), Key("h"), Key("l"): break
                default: return perform(key, of: actions, app: app)
                }
                return .handled
            }
            switch key {
            case Key(.enter): open(actions, of: cursor, app: app)
            case Key(.escape): leave(app: app)
            default: return perform(key, of: actions, app: app)
            }
            return .handled
        }

        /// Puts the cursor on a row and does what Enter does there, as a click does.
        func click(_ row: Line.ID, app: ToyApp) {
            app.give(.overview)
            select(row)
            open(Overview.actions(for: row, app: app), of: row, app: app)
        }

        /// What Enter does on the cursor's row, as the status bar names it: the row's only action, or its actions.
        func enterWord(app: ToyApp) -> String? {
            guard let cursor else { return nil }
            let actions = Overview.actions(for: cursor, app: app)
            return actions.count == 1 ? actions[0].word : actions.isEmpty ? nil : "actions"
        }

        /// Puts the open menu's selection on the action at `index`, as the pointer coming onto it does.
        func selectAction(_ index: Int) {
            if let menu, menu.selected != index { self.menu?.selected = index }
        }

        /// Closes the open menu, as a click outside it does.
        func closeMenu() {
            menu = nil
        }

        /// Does the open menu's action at `index`, as a click on it does.
        func choose(_ index: Int, app: ToyApp) {
            guard let menu else { return }
            let actions = Overview.actions(for: menu.row, app: app)
            if actions.indices.contains(index) { perform(actions[index], app: app) }
        }

        private func open(_ actions: [Action], of row: Line.ID?, app: ToyApp) {
            if actions.count == 1 { perform(actions[0], app: app) }
            else if let row, actions.count > 1 {
                member = nil
                menu = (row, 0)
            }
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

        /// Opens an artifact in the transcript's place, closing the drawer that would cover it.
        func read(_ artifact: ChannelArtifact, app: ToyApp) {
            guard let store = app.transcript?.store else { return }
            app.closeDrawer()
            app.reader.open(artifact, in: store, app: app)
        }
    }
}
