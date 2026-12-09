import Starling
import ToyBoxClient
import ToyBoxKit

/// Managing a channel: one form for New Channel, Edit Channel, Add Agent and Edit Agent, and a question before
/// deleting, each a panel over the frame dimmed as under the palette. They follow ToyBoxClient's
/// `ManagementPresenter`, so each change is sent once, a failure keeps what you entered, and deleting asks first.
struct Management: View {
    let app: ToyApp
    let flow: ManagementFlow

    @Environment(\.size) private var size
    @Environment(\.theme) private var theme

    var body: some View {
        let model = app.management
        VStack(spacing: 0) {
            if flow.isDeletion {
                Confirmation(app: app, model: model, flow: flow, width: min(58, size.columns - 4))
            } else {
                Form(app: app, model: model, flow: flow, width: min(68, size.columns - 4))
            }
        }
        .foregroundStyle(.default, theme.secondary)
        .menuColors(fill: theme.raise, selection: theme.selection, rule: theme.rule)
        .focused(app.focus, equals: .management)
        .onKeyPress { key in model.press(key, app: app) }
    }
}

extension Management {
    /// A deletion's question, in the Mac's words: what it deletes, what that means, and the action in red. While it's
    /// sent the action becomes a spinner, and if it fails the panel says so and offers only to close.
    struct Confirmation: View {
        let app: ToyApp
        let model: Model
        let flow: ManagementFlow
        let width: Int

        @Environment(\.theme) private var theme

        var body: some View {
            let words = Self.words(flow)
            let target = model.target(app: app)
            let deletion = model.presenter.deletion.flatMap { $0.flow == flow ? $0 : nil }
            Panel(width: width) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(" ")
                    Text(deletion?.failed == true ? "Couldn't \(words.action)" : "\(words.verb) \(target ?? words.noun)?")
                        .bold()
                    if deletion?.failed != true {
                        Text(" ")
                        Text(consequence(target: target)).foregroundStyle(theme.secondary)
                    }
                    Text(" ")
                    footer(deletion: deletion, words: words)
                    Text(" ")
                }
                .padding(.horizontal, 1)
            }
        }

        private func footer(deletion: (flow: ManagementFlow, failed: Bool)?, words: Words) -> some View {
            HStack(spacing: 0) {
                switch deletion?.failed {
                case true?:
                    Text("\(Text("⎋").bold()) \(Text("close").foregroundStyle(theme.secondary))")
                case false?:
                    ProgressView().foregroundStyle(theme.secondary)
                    Text(" \(words.pending)").foregroundStyle(theme.secondary)
                case nil:
                    let canDelete = model.canDelete(app: app)
                    Text("\(Text("⏎").bold()) \(Text(words.verb.lowercased()).bold().foregroundStyle(canDelete ? theme.error : theme.secondary))")
                    Text("   \(Text("⎋").bold()) \(Text("cancel").foregroundStyle(theme.secondary))")
                }
            }
        }

        typealias Words = (verb: String, noun: String, action: String, pending: String)

        /// The Mac's words for each deletion.
        static func words(_ flow: ManagementFlow) -> Words {
            switch flow {
            case .removeMember: ("Remove", "agent", "Remove Agent", "Removing…")
            case .deleteRoutine: ("Delete", "routine", "Delete Routine", "Deleting…")
            default: ("Delete", "channel", "Delete Channel", "Deleting…")
            }
        }

        /// What deleting means, in the Mac's words.
        private func consequence(target: String?) -> String {
            guard target != nil else { return "This \(Self.words(flow).noun) is no longer available." }
            let channel = model.store(app)?.details?.name ?? "the channel"
            return switch flow {
            case .removeMember:
                "This removes the member from \(channel) and deletes its private session. Public messages and reactions remain attributed to Deleted agent. This cannot be undone."
            case .deleteRoutine:
                "This stops future scheduled runs of this routine in \(channel). It does not stop work that has already started. This cannot be undone."
            default:
                "This permanently deletes the channel, its public conversation and artifact index, all its agents and their private sessions. Files in the working directory are not deleted. This cannot be undone."
            }
        }
    }
}
