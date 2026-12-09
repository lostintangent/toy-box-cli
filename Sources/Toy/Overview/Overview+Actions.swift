import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Overview {
    /// Something a row does, with the key that does it from the row or from its menu.
    struct Action {
        let key: String
        let title: String
        var isDestructive = false
        /// What the status bar calls Enter while this is the row's only action.
        let word: String
        let perform: @MainActor (ToyApp) -> Void
    }

    /// What a row does, looked up in the open channel's store. A row with one action does it on Enter, and a row with
    /// more opens them in a menu.
    static func actions(for row: Line.ID, app: ToyApp, copy: @escaping @MainActor (String) -> Void) -> [Action] {
        guard let store = app.transcript?.store, let target = store.target else { return [] }
        let management = app.management
        switch row {
        case .purpose:
            return [Action(key: "e", title: "Edit Channel…", word: "edit") {
                management.present(.editChannel(target), app: $0)
            }]
        case .preview:
            guard let url = About(store.details, api: store.api).preview?.url else { return [] }
            return [Action(key: "o", title: "Open", word: "open") { $0.reader.opens(url) }]
        case .agent(let id):
            guard let agent = store.roster.first(where: { $0.id == id }) else { return [] }
            guard id != store.roster.first?.id else { return [reply(to: agent)] }
            return [
                reply(to: agent),
                Action(key: "e", title: "Edit Agent…", word: "edit") {
                    management.present(.editMember(target, agentId: id), app: $0)
                },
                Action(key: "d", title: "Remove Agent…", isDestructive: true, word: "remove") {
                    management.present(.removeMember(target, agentId: id), app: $0)
                },
            ]
        case .addAgent:
            return [Action(key: "a", title: "Add Agent…", word: "add") {
                management.present(.addMember(target, name: ""), app: $0)
            }]
        case .task(let key):
            guard let task = task(at: key, in: store.tasks) else { return [] }
            if task.children?.isEmpty == false {
                let isExpanded = app.overview.disclosure.isExpanded(task, key: key)
                return [Action(key: "⏎", title: isExpanded ? "Fold" : "Unfold", word: isExpanded ? "fold" : "unfold") {
                    $0.overview.disclosure.set(!isExpanded, task, key: key)
                }]
            }
            guard let id = task.artifactId, let artifact = store.artifacts.first(where: { $0.id == id }) else { return [] }
            return [Action(key: "o", title: "Open Artifact", word: "open") { $0.overview.read(artifact, app: $0) }]
        case .artifact(let id):
            guard let artifact = store.artifacts.first(where: { $0.id == id }) else { return [] }
            let link = artifact.url.flatMap(store.api.resourceURL)
            var actions = [Action(key: "o", title: "Open Artifact", word: "open") { $0.overview.read(artifact, app: $0) }]
            if let link { actions.append(Action(key: "c", title: "Copy Link", word: "copy") { _ in copy(link.absoluteString) }) }
            actions.append(Action(key: "d", title: "Remove from Channel", isDestructive: true, word: "remove") { _ in
                // As on the Mac, it's sent once without asking, and the row leaves when the stream says it's gone.
                Task {
                    do { try await store.api.removeArtifact(channelId: store.id, artifactId: artifact.id) }
                    catch ChannelAPIError.http(status: 404, message: _) {}
                    catch {}
                }
            })
            return actions
        case .routine(let id):
            guard store.routines.contains(where: { $0.id == id }) else { return [] }
            return [
                Action(key: "r", title: "Run Now", word: "run") { _ in
                    Task { try? await store.api.runRoutine(channelId: store.id, routineId: id) }
                },
                Action(key: "d", title: "Delete Routine…", isDestructive: true, word: "delete") {
                    management.present(.deleteRoutine(target, routineId: id), app: $0)
                },
            ]
        case .top, .folder, .heading, .empty, .gap:
            return []
        }
    }

    /// The rows the cursor can be on, top to bottom, which the overview draws in the same order: its top, the team,
    /// the tasks the disclosure shows, the artifacts and the routines. Nothing shows until the channel has loaded.
    static func rows(app: ToyApp) -> [Line.ID] {
        guard let store = app.transcript?.store, store.isLoaded else { return [] }
        var rows: [Line.ID] = [.purpose, .preview] + store.roster.teamOrder.map { .agent($0.id) } + [.addAgent]
        func add(_ task: ChannelTask, key: String) {
            rows.append(.task(key))
            guard app.overview.disclosure.isExpanded(task, key: key) else { return }
            for child in task.children ?? [] { add(child, key: "\(key)/\(child.id)") }
        }
        for task in store.tasks { add(task, key: task.id) }
        return rows + store.artifacts.newestFirst.map { .artifact($0.id) } + store.routines.map { .routine($0.id) }
    }

    /// The rows the cursor stops on: every one that does something.
    static func stops(app: ToyApp) -> [Line.ID] {
        rows(app: app).filter { !actions(for: $0, app: app, copy: { _ in }).isEmpty }
    }

    /// The task with `key`, its id under its parents' ids.
    static func task(at key: String, in tasks: [ChannelTask]) -> ChannelTask? {
        var tasks = tasks
        var found: ChannelTask?
        for id in key.split(separator: "/") {
            found = tasks.first { $0.id == id }
            tasks = found?.children ?? []
        }
        return found
    }

    /// Starts the draft with the agent's mention and gives the composer the keyboard, closing the drawer over it.
    private static func reply(to agent: ChannelAgent) -> Action {
        Action(key: "r", title: "Reply to \(agent.name)", word: "reply") { app in
            app.overview.closeDrawer(app: app)
            app.composer?.reply(to: agent)
            app.focus.current = .composer
        }
    }

    /// A row's actions, under it, as the transcript's menu is: each action's key in bold, the destructive ones in
    /// red, and the one Enter does on the selection's fill with the accent's bar.
    struct ActionMenu: View, Equatable {
        let actions: [(key: String, title: String, isDestructive: Bool)]
        let selected: Int
        let accent: Color
        let theme: Theme

        var body: some View {
            let keys = actions.map { ColumnWidth.of($0.key) }.max() ?? 1
            let titles = actions.map { ColumnWidth.of($0.title) }.max() ?? 0
            Panel(width: 2 + keys + 2 + titles + 2 + 2) {
                ForEach(actions.indices, id: \.self) { index in
                    let action = actions[index]
                    let isSelected = index == selected
                    let title = Text(action.title).foregroundStyle(action.isDestructive ? theme.error : .default)
                    Text("\(Text(isSelected ? Glyphs.cursor : " ").foregroundStyle(accent)) \(Text(action.key).bold())  \(title)")
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isSelected ? theme.selection : theme.raise)
                }
            }
        }

        static func == (lhs: ActionMenu, rhs: ActionMenu) -> Bool {
            lhs.actions.map(\.title) == rhs.actions.map(\.title) && lhs.selected == rhs.selected && lhs.accent == rhs.accent
                && lhs.theme == rhs.theme
        }
    }
}
