import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Management {
    /// The flow on screen, which ToyBoxClient's `ManagementPresenter` holds as the Apple apps' sheets do: its entries,
    /// its one write and whether it failed. Beside it, what the form needs of its own: the field you're on and the
    /// server's models.
    @Observable
    final class Model {
        let presenter = ManagementPresenter()
        /// The field you're on.
        let field = Focus<Field>(.name)
        /// The server's models for the form, once they've loaded, or why they couldn't.
        private(set) var models: ModelCatalog?
        private(set) var modelsError: String?
        @ObservationIgnored private var loading: Task<Void, Never>?

        enum Field: Hashable {
            case server, name, purpose, model, reasoning, context
        }

        var flow: ManagementFlow? { presenter.flow }

        /// Opens a form or a question over the frame, with the keyboard, which closing gives back to what asked.
        func present(_ flow: ManagementFlow, app: ToyApp) {
            app.palette.close(app: app)
            presenter.present(flow)
            field.current = .name
            app.give(.management)
            guard !flow.isDeletion else { return }
            if let store = store(app) { presenter.load(from: store) }
            loadModels(app: app)
        }

        /// New Channel, on the open channel's server, or the first one without an open channel.
        func newChannel(app: ToyApp) {
            guard let server = app.openChannel?.serverURL ?? app.servers.catalogs.first?.api.baseURL.absoluteString
            else { return }
            present(.newChannel(server: server), app: app)
        }

        /// Closes the flow, keeping nothing, and gives the keyboard back.
        func close(app: ToyApp) {
            loading?.cancel()
            presenter.flow = nil
            models = nil
            modelsError = nil
            app.giveBack(from: .management)
        }

        /// The channel the flow manages, which is open, so its store is there. New Channel has none.
        func store(_ app: ToyApp) -> ChannelStore? {
            guard let target = flow?.target, let catalog = flow?.catalog(in: app.servers.catalogs) else { return nil }
            return catalog.existingChannel(id: target.channelID)
        }

        /// What's typed in the name, and in the purpose or the role, kept in the presenter's form alone.
        var name: String {
            get { isMember ? presenter.memberForm.name : presenter.channelForm.name }
            set { if isMember { presenter.memberForm.name = newValue } else { presenter.channelForm.name = newValue } }
        }

        var purpose: String {
            get { isMember ? presenter.memberForm.role : presenter.channelForm.purpose }
            set { if isMember { presenter.memberForm.role = newValue } else { presenter.channelForm.purpose = newValue } }
        }

        /// The provider an edited channel or agent is held to, since its model changes only within it.
        private var provider: String? {
            switch flow {
            case .editChannel?: presenter.channelForm.channel?.model.provider
            case .editMember?: presenter.memberForm.member?.model?.provider
            default: nil
            }
        }

        var isMember: Bool {
            switch flow {
            case .addMember?, .editMember?: true
            default: false
            }
        }

        // MARK: Models

        /// The model the form will send.
        var model: ModelConfiguration? { isMember ? presenter.memberForm.model : presenter.channelForm.model }

        var selection: ChannelModelSelection { ChannelModelSelection(model: model, catalog: models, provider: provider) }

        private func setModel(_ model: ModelConfiguration?) {
            if isMember { presenter.memberForm.model = model } else { presenter.channelForm.model = model }
        }

        /// Loads the server's models, or an agent's, as the Apple apps' model fields do, and starts a new channel or
        /// agent on the server's default.
        private func loadModels(app: ToyApp) {
            loading?.cancel()
            models = nil
            modelsError = nil
            guard let flow, let catalog = flow.catalog(in: app.servers.catalogs) else { return }
            let api = catalog.api
            loading = Task { [weak self] in
                do {
                    let models = if case .editMember(let target, let agentId) = flow {
                        try await api.memberModels(channelId: target.channelID, agentId: agentId)
                    } else {
                        try await api.models()
                    }
                    guard let self, !Task.isCancelled, self.flow?.id == flow.id else { return }
                    self.models = models
                    if let model = selection.defaultModel { setModel(model) }
                } catch {
                    guard let self, !Task.isCancelled else { return }
                    if case ChannelAPIError.http(status: 404, message: _) = error {
                        modelsError = "Models aren't available on this server."
                    } else {
                        modelsError = "Models could not be loaded. \(error.localizedDescription)"
                    }
                }
            }
        }

        /// New Channel on another server, whose models load fresh.
        func choose(server: String, app: ToyApp) {
            presenter.flow = .newChannel(server: server)
            setModel(nil)
            loadModels(app: app)
        }

        /// The chosen model as its picker tags it, `provider/id`.
        var modelKey: String {
            get { selection.key }
            set { setModel(selection.selecting(newValue)) }
        }

        /// What the model's picker shows while none of its choices is chosen.
        var modelStatus: String {
            if let model { "\(model.name) (current)" }
            else if modelsError != nil { "Couldn't Load" }
            else { models == nil ? "Loading…" : "Choose a Model" }
        }

        /// The chosen model's reasoning effort and context tier, as their pickers tag them.
        var reasoning: String {
            get { selection.selected?.resolvedReasoningEffort(requested: model?.options["reasoningEffort"]?.string) ?? "" }
            set { setOption("reasoningEffort", to: newValue) }
        }

        var context: String {
            get { selection.selected?.resolvedContextTier(requested: model?.options["contextTier"]?.string) ?? "" }
            set { setOption("contextTier", to: newValue) }
        }

        private func setOption(_ key: String, to value: String) {
            guard var model else { return }
            model.options[key] = .string(value)
            setModel(model)
        }

        // MARK: Keys

        /// Whether the form can be sent now: its entries are complete and valid, an edit changes something, nothing's
        /// on its way, and its channel is connected.
        func canSend(app: ToyApp) -> Bool {
            guard !presenter.isPending, let flow else { return false }
            let store = store(app)
            if flow.target != nil, store?.phase.isConnected != true { return false }
            return isMember ? presenter.memberForm.isSubmittable(in: store?.roster ?? [])
                : presenter.channelForm.isSubmittable
        }

        /// Enter sends the form from any field, and Esc cancels it, as the form's fields pass both on. A question takes
        /// Enter to delete and Esc to cancel.
        func press(_ key: Key, app: ToyApp) -> KeyPress.Result {
            guard let flow else { return .ignored }
            if flow.isDeletion { return pressInQuestion(key, flow: flow, app: app) }
            switch key {
            case Key(.enter): send(app: app)
            case Key(.escape) where !presenter.isPending: close(app: app)
            default: return .ignored
            }
            return .handled
        }

        private func pressInQuestion(_ key: Key, flow: ManagementFlow, app: ToyApp) -> KeyPress.Result {
            switch key {
            case Key(.enter) where presenter.deletion == nil && canDelete(app: app):
                guard let catalog = flow.catalog(in: app.servers.catalogs) else { break }
                Task {
                    await presenter.delete(flow, on: catalog)
                    if presenter.flow == nil { close(app: app) }
                }
            case Key(.escape) where presenter.deletion?.failed != false: close(app: app)
            default: break
            }
            // A question holds the keyboard until it's answered.
            return .handled
        }

        /// What a question deletes, by name, or nil once it's gone.
        func target(app: ToyApp) -> String? {
            switch flow {
            case .deleteChannel(let target)?: app.servers.catalogs.listed(target)?.name
            case .removeMember(_, let id)?: store(app)?.roster.dropFirst().first { $0.id == id }?.name
            case .deleteRoutine(_, let id)?: store(app)?.routines.first { $0.id == id }?.title
            default: nil
            }
        }

        /// Whether the question can delete now, with what it deletes still there and its channel or server connected.
        func canDelete(app: ToyApp) -> Bool {
            guard target(app: app) != nil else { return false }
            if case .deleteChannel? = flow { return flow?.catalog(in: app.servers.catalogs)?.phase == .connected }
            return store(app)?.phase.isConnected == true
        }

        /// Sends the form once, as the presenter does. It closes when the write lands, and New Channel opens the
        /// channel it made. A failure keeps everything typed and says why.
        func send(app: ToyApp) {
            guard canSend(app: app), let catalog = flow?.catalog(in: app.servers.catalogs) else { return }
            Task {
                await presenter.save(on: catalog)
                guard presenter.flow == nil else { return }
                if let created = presenter.createdChannel?.target { app.open(created) }
                close(app: app)
            }
        }
    }
}
