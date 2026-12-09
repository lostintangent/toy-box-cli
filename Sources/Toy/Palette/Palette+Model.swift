import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Palette {
    /// What the palette keeps of its own: the query while it's open, the row it's on, whether the keys panel shows,
    /// the channels opened most recently, and what had the keyboard before it, which closing gives back.
    @Observable
    final class Model {
        /// The query being typed, from ⌃K until the palette closes.
        private(set) var query: EditableText?
        /// The row the selection is on, counted among the rows that show.
        var selected = 0
        private(set) var showsKeys = false
        /// The channels opened this run, newest first.
        @ObservationIgnored private(set) var recents: [ChannelTarget] = []
        @ObservationIgnored private var focusBefore: ToyApp.Focused?

        var isOpen: Bool { query != nil }

        /// Remembers a channel just opened, which leads the palette's channels after those that need you.
        func visit(_ target: ChannelTarget) {
            recents.removeAll { $0 == target }
            recents.insert(target, at: 0)
            if recents.count > 10 { recents.removeLast() }
        }

        /// ⌃K: opens the palette with nothing typed, closing the drawer that would sit under it, or closes it.
        func toggle(app: ToyApp) {
            if isOpen { return close(app: app) }
            showsKeys = false
            app.overview.closeDrawer(app: app)
            if app.focus.current != .palette { focusBefore = app.focus.current }
            query = EditableText()
            selected = 0
            app.focus.current = .palette
        }

        /// Closes the palette or the keys panel, giving the keyboard back to what had it.
        func close(app: ToyApp) {
            query = nil
            showsKeys = false
            if app.focus.current == .palette { app.focus.current = focusBefore ?? .transcript }
            focusBefore = nil
        }

        /// `?`: the keys that matter where you are, over everything until a key closes them.
        func showKeys(app: ToyApp) {
            if isOpen { close(app: app) }
            app.overview.closeDrawer(app: app)
            if app.focus.current != .palette { focusBefore = app.focus.current }
            showsKeys = true
            app.focus.current = .palette
        }

        /// ↑↓ move the selection, Enter does what it's on and closes the palette, and Esc or ⌃K closes it.
        func press(_ key: Key, items: [Item], app: ToyApp) -> KeyPress.Result {
            switch key {
            case Key(.down), Key("n", .control): selected = min(selected + 1, max(0, items.count - 1))
            case Key(.up), Key("p", .control): selected = max(selected - 1, 0)
            case Key(.enter): if items.indices.contains(selected) { perform(items[selected], app: app) }
            case Key(.escape), Key("k", .control): close(app: app)
            default: return .ignored
            }
            return .handled
        }

        func perform(_ item: Item, app: ToyApp) {
            close(app: app)
            item.perform(app)
        }

        /// What the palette offers for `query`, at most `rows` of it: the channels on every server, the actions, and
        /// the open channel's artifacts, agents and tasks, in that order, each group ranked as the Mac ranks its
        /// channel choices. With nothing typed, the channels that need you lead, then the ones opened recently.
        static func items(_ query: String, app: ToyApp, panes: Panes, theme: Theme, rows: Int) -> [Item] {
            var groups: [[Item]] = []
            func add(_ group: [Item], limit: Int = .max) {
                groups.append(group.ranked(matching: query, by: \.title).prefix(limit).map { $0.element.matched($0.match) })
            }
            add(channels(query, app: app, theme: theme), limit: query.isEmpty ? 3 : .max)
            add(actions(app, panes: panes, theme: theme))
            if let store = app.transcript?.store {
                add(artifacts(store, theme: theme))
                add(agents(store, isDocked: panes.isOverviewDocked, theme: theme))
                add(tasks(store, isDocked: panes.isOverviewDocked, theme: theme))
            }
            // With a query, the group with the best match leads, so its best match is the first row.
            if !query.isEmpty {
                let best = { (group: [Item]) in group.first?.match?.kind ?? .letters }
                groups = groups.enumerated().sorted { (best($0.element), $0.offset) < (best($1.element), $1.offset) }
                    .map(\.element)
            }
            return Array(groups.joined().prefix(rows))
        }

        private static func channels(_ query: String, app: ToyApp, theme: Theme) -> [Item] {
            let open = app.openChannel
            let choices = app.servers.catalogs.choices(matching: "", recents: app.palette.recents)
            var ordered = (choices.recent + choices.others.flatMap(\.self)).filter { $0.target != open }
            func attention(_ choice: ChannelCatalogStore.Choice) -> Channel.Attention? {
                ChannelListing(catalog: choice.catalog, openChannelIDs: choice.catalog.openChannelIDs(open))
                    .attention(choice.channel)
            }
            if query.isEmpty {
                // Those that need you, waiting first, then the recent ones, leaving out what's archived.
                let rank = { (choice: ChannelCatalogStore.Choice) in
                    attention(choice).flatMap { [.waiting, .finished, .unread].firstIndex(of: $0) } ?? 3
                }
                ordered = ordered.filter { $0.channel.group != .archived }.enumerated()
                    .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
            }
            return ordered.map { choice in
                let mark = attention(choice).map { Text("\(Glyphs.attention($0, theme: theme)) ") } ?? Text("")
                return Item(id: "channel-\(choice.target.identifier)", group: .channels, icon: .channel(choice.channel),
                            title: choice.channel.name,
                            detail: Text("\(mark)\(Text(verbatim: choice.catalog.name).foregroundStyle(theme.secondary))"),
                            perform: { $0.open(choice.target) })
            }
        }

        /// Every action that does something here, with its key, in the Mac's words for its commands.
        private static func actions(_ app: ToyApp, panes: Panes, theme: Theme) -> [Item] {
            var actions: [Item] = []
            func action(_ glyph: String, ink: Color? = nil, _ title: String, key: String,
                        _ perform: @escaping @MainActor (ToyApp) -> Void) {
                actions.append(Item(id: "action-\(title)", group: .actions, icon: .glyph(glyph, ink: ink), title: title,
                                    detail: Text(key).bold(), perform: perform))
            }
            if let transcript = app.transcript {
                action("⇄", transcript.filter == .yours ? "All Messages" : "Your Messages", key: "F2") {
                    $0.transcript?.switchFilter()
                }
                action("/", "Find…", key: "⌃F") { $0.startFinding() }
                action("↓", "Jump to Latest", key: "⌃J") { $0.transcript?.scrollToEnd() }
                if transcript.store.requestSequence != nil {
                    action("?", ink: theme.waiting, "Jump to Input Needed", key: "⌃R") { $0.browseRequest() }
                }
            }
            // Amber, as a channel that needs you reads in the list.
            action("?", ink: theme.waiting, "Next Channel Needing Attention", key: "⌥N") {
                $0.channelList.openNextNeedingYou(app: $0)
            }
            action("›", "Next Channel", key: "⌥↓") { $0.channelList.openAdjacent(.next, app: $0) }
            action("‹", "Previous Channel", key: "⌥↑") { $0.channelList.openAdjacent(.previous, app: $0) }
            let list = app.channelList
            let showsList = panes.isChannelListDocked ? !list.isHiddenWhenDocked : list.isOpenAsDrawer
            action("▸", showsList ? "Hide Channels" : "Show Channels", key: "⌃B") {
                $0.channelList.toggle(isDocked: panes.isChannelListDocked, app: $0)
            }
            if app.transcript != nil {
                let overview = app.overview
                let showsOverview = panes.isOverviewDocked && !overview.isHiddenWhenDocked
                action("▸", showsOverview ? "Hide Overview" : "Show Overview", key: "⌃O") {
                    if showsOverview { $0.overview.isHiddenWhenDocked = true }
                    else { $0.overview.toggle(isDocked: panes.isOverviewDocked, app: $0) }
                }
            }
            action("+", "New Channel…", key: "⌃N") { $0.management.newChannel(app: $0) }
            if let target = app.openChannel, let catalog = app.servers.catalogs.first(at: target.serverURL),
               let group = catalog.channels.first(where: { $0.id == target.channelID }).map(\.group) {
                action("✎", "Edit Channel…", key: "") { $0.management.present(.editChannel(target), app: $0) }
                action("+", "Add Agent…", key: "") { $0.management.present(.addMember(target, name: ""), app: $0) }
                // A channel is in one group at a time, so pinning an archived one moves it straight to Pinned. Each shows
                // at once and is sent once, as the catalog does it.
                func file(_ group: Channel.Group?) -> @MainActor (ToyApp) -> Void {
                    { _ in Task<Void, Never> { await catalog.edit(EditChannelInput(group: group.map { .set($0) } ?? .clear), for: target.channelID) } }
                }
                action("✎", group == .pinned ? "Unpin Channel" : "Pin Channel", key: "", file(group == .pinned ? nil : .pinned))
                action("✎", group == .archived ? "Unarchive Channel" : "Archive Channel", key: "",
                       file(group == .archived ? nil : .archived))
                action("−", "Delete Channel…", key: "") { $0.management.present(.deleteChannel(target), app: $0) }
            }
            action("?", "Keys", key: "?") { $0.palette.showKeys(app: $0) }
            return actions
        }

        private static func artifacts(_ store: ChannelStore, theme: Theme) -> [Item] {
            store.artifacts.newestFirst.map { artifact in
                var detail = [ArtifactContentKind(artifact).label(for: artifact)]
                switch store.artifactShares[artifact.file.id]?.actor?.type {
                case "user": detail.append("You")
                case "agent":
                    if let id = store.artifactShares[artifact.file.id]?.actor?.agentId {
                        detail.append(ChannelAgent(id: id, in: store.roster).name)
                    }
                default: break
                }
                return Item(id: "artifact-\(artifact.id)", group: .artifacts, icon: .glyph("▤", ink: nil), title: artifact.title,
                            detail: Text(detail.joined(separator: " · ")).foregroundStyle(theme.secondary),
                            perform: { $0.reader.open(artifact, in: store, app: $0) })
            }
        }

        /// The team, each with their status, or an idle one's role. Choosing one shows them in the overview.
        private static func agents(_ store: ChannelStore, isDocked: Bool, theme: Theme) -> [Item] {
            let isAvailable = !store.phase.isUnavailable
            return store.roster.teamOrder.map { agent in
                let presence = store.presence[agent.id]
                let status = ChannelAgent.StatusLine(presence: presence, isAvailable: isAvailable)
                let role = agent.role?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let words = status.cue == .none && isAvailable && presence != nil && !role.isEmpty ? role : status.text
                return Item(id: "agent-\(agent.id)", group: .agents, icon: .agent(agent), title: agent.name,
                            detail: Text(verbatim: words).foregroundStyle(theme.secondary),
                            perform: { $0.overview.show(.agent(agent.id), isDocked: isDocked, app: $0) })
            }
        }

        /// Every task in the tree, parents before their children, each with its owner. Choosing one shows it in the
        /// overview, unfolding the parents it's under.
        private static func tasks(_ store: ChannelStore, isDocked: Bool, theme: Theme) -> [Item] {
            var items: [Item] = []
            func add(_ task: ChannelTask, key: String, parents: [(task: ChannelTask, key: String)]) {
                items.append(Item(id: "task-\(key)", group: .tasks, icon: .glyph(Overview.TaskRow.mark(task.status), ink: nil),
                                  title: task.title.trimmingCharacters(in: .whitespacesAndNewlines),
                                  detail: Text(verbatim: task.owner(in: store.roster)?.name ?? "")
                                      .foregroundStyle(theme.secondary),
                                  perform: { app in
                                      for parent in parents where !app.overview.disclosure.isExpanded(parent.task, key: parent.key) {
                                          app.overview.disclosure.set(true, parent.task, key: parent.key)
                                      }
                                      app.overview.show(.task(key), isDocked: isDocked, app: app)
                                  }))
                for child in task.children ?? [] {
                    add(child, key: "\(key)/\(child.id)", parents: parents + [(task, key)])
                }
            }
            for task in store.tasks { add(task, key: task.id, parents: []) }
            return items
        }
    }

    /// One row the palette offers: what it is, how it looks, and what Enter does.
    struct Item: Identifiable {
        enum Group {
            case channels, actions, artifacts, agents, tasks

            var title: String {
                switch self {
                case .channels: "Channels"
                case .actions: "Actions"
                case .artifacts: "Artifacts"
                case .agents: "Agents"
                case .tasks: "Tasks"
                }
            }
        }

        enum Icon {
            case channel(Channel)
            case agent(ChannelAgent)
            /// A glyph in its own ink, or the secondary ink without one.
            case glyph(String, ink: Color?)
        }

        let id: String
        let group: Group
        let icon: Icon
        let title: String
        /// What sits at the row's end: a channel's attention and server, an action's key, an artifact's kind and
        /// author, an agent's status or a task's owner.
        let detail: Text
        let perform: @MainActor (ToyApp) -> Void
        /// How the query matched the title, whose letters draw bold.
        private(set) var match: TextMatch?

        init(id: String, group: Group, icon: Icon, title: String, detail: Text,
             perform: @escaping @MainActor (ToyApp) -> Void) {
            self.id = id
            self.group = group
            self.icon = icon
            self.title = title
            self.detail = detail
            self.perform = perform
        }

        func matched(_ match: TextMatch) -> Item {
            var item = self
            item.match = match
            return item
        }
    }
}
