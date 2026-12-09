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

    /// What a row does. A row with one action does it on Enter, and a row with more opens them in a menu.
    static func actions(for line: Line, app: ToyApp, copy: @escaping @MainActor (String) -> Void) -> [Action] {
        guard let store = app.transcript?.store, let target = store.target else { return [] }
        let management = app.management
        switch line {
        case .purpose:
            return [Action(key: "e", title: "Edit Channel…", word: "edit") {
                management.present(.editChannel(target), app: $0)
            }]
        case .preview(let row):
            guard let url = row.url else { return [] }
            return [Action(key: "o", title: "Open", word: "open") { $0.reader.opens(url) }]
        case .agent(let row) where row.agent.id == store.roster.first?.id:
            return [reply(to: row.agent)]
        case .agent(let row):
            let id = row.agent.id
            return [
                reply(to: row.agent),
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
        case .task(let row) where row.isParent:
            return [Action(key: "⏎", title: row.isExpanded ? "Fold" : "Unfold", word: row.isExpanded ? "fold" : "unfold") {
                $0.overview.disclosure.set(!row.isExpanded, row.task, key: row.key)
            }]
        case .task(let row):
            guard let id = row.task.artifactId, let artifact = store.artifacts.first(where: { $0.id == id }) else {
                return []
            }
            return [Action(key: "o", title: "Open Artifact", word: "open") { $0.overview.read(artifact, app: $0) }]
        case .artifact(let row):
            let artifact = row.artifact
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
        case .routine(let row):
            let routine = row.routine
            return [
                Action(key: "r", title: "Run Now", word: "run") { _ in
                    Task { try? await store.api.runRoutine(channelId: store.id, routineId: routine.id) }
                },
                Action(key: "d", title: "Delete Routine…", isDestructive: true, word: "delete") {
                    management.present(.deleteRoutine(target, routineId: routine.id), app: $0)
                },
            ]
        default:
            return []
        }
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
