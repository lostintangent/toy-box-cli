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
        /// Whether a divider comes before it in the menu, where the Mac's has one.
        var followsDivider = false
        /// What the status bar calls Enter while this is the row's only action.
        let word: String
        let perform: @MainActor (ToyApp) -> Void

        /// The key as its menu takes it.
        var shortcut: Key { key == "⏎" ? Key(.enter) : Key(Character(key)) }
    }

    /// What a row does, looked up in the open channel's store. A row with one action does it on Enter, and a row with
    /// more opens them in a menu.
    static func actions(for row: Line.ID, app: ToyApp) -> [Action] {
        guard let store = app.transcript?.store, let target = store.target else { return [] }
        let management = app.management
        switch row {
        case .heading(let section):
            // The Mac's Hide and Show.
            let isCollapsed = app.overview.collapsed.contains(section)
            return [Action(key: "⏎", title: isCollapsed ? "Show" : "Hide", word: isCollapsed ? "show" : "hide") { _ in
                if isCollapsed { app.overview.collapsed.remove(section) } else { app.overview.collapsed.insert(section) }
            }]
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
                Action(key: "e", title: "Edit Agent…", followsDivider: true, word: "edit") {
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
            if let link {
                actions.append(Action(key: "c", title: "Copy Link", followsDivider: true, word: "copy") { _ in
                    Clipboard.copy(link.absoluteString)
                })
            }
            actions.append(Action(key: "d", title: "Remove from Channel", isDestructive: true, followsDivider: true,
                                  word: "remove") { _ in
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
                Action(key: "d", title: "Delete Routine…", isDestructive: true, followsDivider: true,
                       word: "delete") {
                    management.present(.deleteRoutine(target, routineId: id), app: $0)
                },
            ]
        case .top, .folder, .empty, .gap:
            return []
        }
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
            app.closeDrawer()
            app.composer?.reply(to: agent)
            app.focus.current = .composer
        }
    }
}
