import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The overview: the open channel's purpose, folder and preview, then its team with each agent's status, its tasks
/// with their progress, its artifacts and its routines, as the web's channel pane lists them. It docks at the right
/// edge where there's room and slides over the transcript as a drawer where there isn't. It reads the channel's store
/// as it draws, so it holds nothing of the channel's.
struct Overview: View {
    let app: ToyApp
    let store: ChannelStore
    /// The pane's width, whose first column is its edge's rule.
    let width: Int

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.clock) private var clock

    var body: some View {
        let model = app.overview
        let accent = theme.accent(store.target.flatMap { app.servers.catalogs.first(at: $0.serverURL)?.accentColor })
        HStack(alignment: .top, spacing: 0) {
            Divider().foregroundStyle(theme.rule)
            // Artifacts' ages read again at each minute, and only the rows whose words changed draw again.
            TimelineView(.everyMinute) { _ in
                let lines = Self.lines(model: model, app: app, store: store, width: width, accent: accent, theme: theme,
                                       now: app.now(), isShort: Panes.isShort(rows: size.rows))
                // The cursor stops on the rows that do something.
                let stops = Set(lines.map(\.id).filter { !Self.actions(for: $0, app: app).isEmpty })
                List(lines, selection: Binding(get: { model.cursor }, set: { model.select($0) })) { line in
                    if case .agent(let row) = line {
                        member(row.member, on: line.onTapGesture { model.click(line.id, app: app) })
                    } else if stops.contains(line.id) {
                        line.onTapGesture { model.click(line.id, app: app) }
                    } else {
                        line.selectionDisabled()
                    }
                }
                .scrollPosition(model.scroll)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.panel)
        // Inside the focus, so an open menu takes ↑ and ↓ before the list does.
        .onKeyPress { key in model.press(key, app: app) }
        .focused(app.focus, equals: .overview)
        // Leaving the overview closes a member the cursor showed.
        .onChange(of: app.focus.current == .overview) { _, isHere in
            if !isHere, model.member != nil { model.member = nil }
        }
        // The cursor resting half a second on a member shows them, as the pointer resting does.
        .task(id: resting(model)) {
            guard let member = resting(model), model.member == nil else { return }
            do { try await clock.sleep(for: .milliseconds(500)) } catch { return }
            if resting(model) == member { model.member = member }
        }
    }

    /// The member the overview's cursor is on while it has the keyboard.
    private func resting(_ model: Model) -> String? {
        guard app.focus.current == .overview, case .agent(let id)? = model.cursor else { return nil }
        return id
    }

    /// A team member's row, which shows them whole while the pointer rests on it. The members share the one open, so
    /// one shows at a time. Where 30 columns or more are free beside the overview, it sits a column left of its edge
    /// with its top on the member's first line, up to 40 wide. Otherwise it opens under the row, as wide as the
    /// overview less a column each side.
    @ViewBuilder private func member(_ member: Member, on row: some View) -> some View {
        let model = app.overview
        let id = member.agent.id
        let isShown = Binding(get: { model.member == id },
                              set: { if $0 { model.member = id } else if model.member == id { model.member = nil } })
        // The overview's edge is its first column, and the row starts after it.
        let beside = size.columns - width - 1
        if beside >= 30 {
            row.popover(isPresented: isShown, arrowEdge: .leading, presentsOnHover: true) {
                MemberPopover(members: [member], width: min(MemberPopover.widest, beside)).padding(.trailing, 2)
            }
        } else {
            row.popover(isPresented: isShown, arrowEdge: .bottom, presentsOnHover: true) {
                MemberPopover(members: [member], width: max(1, width - 2))
            }
        }
    }

    /// The rows, with the open menu's actions under its row.
    static func lines(model: Model, app: ToyApp, store: ChannelStore, width: Int, accent: Color, theme: Theme, now: Date,
                      isShort: Bool = false) -> [Line] {
        var context = Context(store: store, disclosure: model.disclosure,
                              cursor: app.focus.current == .overview ? model.cursor : nil, width: width, accent: accent,
                              theme: theme, now: now, locale: app.calendar.locale ?? .current, isShort: isShort,
                              collapsed: model.collapsed)
        if let open = model.menu {
            let actions = Self.actions(for: open.row, app: app).map { ($0.key, $0.title, $0.isDestructive) }
            context.menu = (open.row, ActionMenu(actions: actions, selected: open.selected, accent: accent, theme: theme,
                                                 choose: { model.choose($0, app: app) },
                                                 select: { model.selectAction($0) }, close: { model.closeMenu() }))
        }
        return Self.lines(context)
    }
}
