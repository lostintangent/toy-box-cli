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
            disclosure = ChannelTask.Disclosure()
            scroll.scrollTo(edge: .top)
        }

        /// ⌃O: gives the overview the keyboard, showing it if it was hidden or sliding it out where it's a drawer, or
        /// takes it away again while it has the keyboard. Only one drawer is out at a time.
        func toggle(isDocked: Bool, app: ToyApp) {
            guard app.transcript != nil else { return }
            if app.focus.current == .overview {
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

        /// Gives the keyboard back to what had it before, closing the drawer. The channel list's drawer, which the
        /// overview's closed, comes back out if the list had the keyboard.
        func leave(app: ToyApp) {
            isOpenAsDrawer = false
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

        /// ↑↓ or j and k move the cursor through the rows that do something, Enter does what its row does, and Esc
        /// gives the keyboard back.
        func press(_ key: Key, lines: [Line], app: ToyApp) -> KeyPress.Result {
            switch key {
            case Key(.down), Key("j"): move(by: 1, in: lines)
            case Key(.up), Key("k"): move(by: -1, in: lines)
            case Key(.enter): activate(lines.first { $0.id == cursor } ?? lines.first(where: \.holdsCursor))
            case Key(.escape): leave(app: app)
            default: return .ignored
            }
            return .handled
        }

        /// Puts the cursor on a row and does what it does, as a click does.
        func click(_ line: Line, app: ToyApp) {
            if app.focus.current != .overview {
                focusBefore = app.focus.current
                app.focus.current = .overview
            }
            cursor = line.id
            activate(line)
        }

        private func move(by step: Int, in lines: [Line]) {
            let stops = lines.filter(\.holdsCursor).map(\.id)
            guard !stops.isEmpty else { return }
            let index = cursor.flatMap(stops.firstIndex) ?? (step > 0 ? -1 : stops.count)
            let next = stops[min(max(index + step, 0), stops.count - 1)]
            cursor = next
            scroll.scrollTo(id: next)
        }

        /// A parent task folds its children away or brings them back.
        private func activate(_ line: Line?) {
            switch line {
            case .task(let row)? where row.isParent:
                cursor = row.id
                disclosure.set(!row.isExpanded, row.task, key: row.key)
            default: break
            }
        }
    }
}

extension Overview.TaskRow {
    var id: Overview.Line.ID { .task(key) }
}
