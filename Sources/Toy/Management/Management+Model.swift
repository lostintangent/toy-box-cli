import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Management {
    /// The flow on screen, which ToyBoxClient's `ManagementPresenter` holds as the Apple apps' sheets do: its entries,
    /// its one write and whether it failed. Beside it, what the form needs of its own: the field you're on, the text
    /// you're typing, the server's models, and an open choice's menu.
    @Observable
    final class Model {
        let presenter = ManagementPresenter()
        /// The field you're on.
        var field: Field = .name
        /// What's typed in the name and in the purpose or role, which the presenter's form takes when it's sent.
        var name = ""
        var purpose = ""
        /// The server's models for the form, once they've loaded, or why they couldn't.
        private(set) var models: ModelCatalog?
        private(set) var modelsError: String?
        /// A choice field's choices open in a menu, narrowed by what's typed, and the one Enter takes.
        private(set) var menu: Menu?
        @ObservationIgnored private var focusBefore: ToyApp.Focused?
        @ObservationIgnored private var loading: Task<Void, Never>?
        /// The provider an edited channel or agent is held to, since its model changes only within it.
        @ObservationIgnored private var provider: String?

        enum Field: Hashable {
            case server, name, purpose, model, reasoning, context

            var isChoice: Bool { ![.name, .purpose].contains(self) }
        }

        struct Menu {
            let field: Field
            var query = ""
            var selected: Int
        }

        var flow: ManagementFlow? { presenter.flow }

        /// What's typed in the open menu, which narrows its choices.
        var menuQuery: String {
            get { menu?.query ?? "" }
            set { menu?.query = newValue }
        }

        /// Opens a form or a question over the frame, with the keyboard, which closing gives back to what asked.
        func present(_ flow: ManagementFlow, app: ToyApp) {
            app.palette.close(app: app)
            if app.focus.current != .management { focusBefore = app.focus.current }
            presenter.present(flow)
            field = .name
            menu = nil
            name = ""
            purpose = ""
            if case .addMember(_, let name) = flow { self.name = name }
            app.focus.current = .management
            guard !flow.isDeletion else { return }
            if let store = store(app) {
                presenter.load(from: store)
                name = isMember ? presenter.memberForm.name : presenter.channelForm.name
                purpose = isMember ? presenter.memberForm.role : presenter.channelForm.purpose
            }
            provider = switch flow {
            case .editChannel: presenter.channelForm.channel?.model.provider
            case .editMember: presenter.memberForm.member?.model?.provider
            default: nil
            }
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
            menu = nil
            models = nil
            modelsError = nil
            if app.focus.current == .management { app.focus.current = focusBefore ?? .transcript }
            focusBefore = nil
        }

        /// The channel the flow manages. New Channel has none.
        func store(_ app: ToyApp) -> ChannelStore? {
            guard let target = flow?.target, let catalog = flow?.catalog(in: app.servers.catalogs) else { return nil }
            return catalog.existingChannel(id: target.channelID) ?? catalog.channel(id: target.channelID)
        }

        /// The entries as the presenter's forms hold them, with what's typed.
        var channelForm: ChannelForm {
            var form = presenter.channelForm
            form.name = name
            form.purpose = purpose
            return form
        }

        var memberForm: MemberForm {
            var form = presenter.memberForm
            form.name = name
            form.role = purpose
            return form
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

        /// A choice field's choices in words, and which one is chosen.
        func choices(_ field: Field, app: ToyApp) -> (labels: [String], chosen: Int?) {
            let selected = selection.selected
            switch field {
            case .server:
                let servers = app.servers.shown
                return (servers.map(\.name), servers.firstIndex { $0.api.baseURL.absoluteString == flow?.server })
            case .model:
                let choices = selection.choices
                return (choices.map(\.name), choices.firstIndex { $0.provider == model?.provider && $0.id == model?.name })
            case .reasoning:
                let values = selected?.supportedReasoningEfforts ?? []
                let chosen = selected?.resolvedReasoningEffort(requested: model?.options["reasoningEffort"]?.string)
                return (values.map(Self.label), values.firstIndex { $0 == chosen })
            case .context:
                let tiers = selected?.supportedContextTiers ?? []
                let chosen = selected?.resolvedContextTier(requested: model?.options["contextTier"]?.string)
                return (tiers.map(\.label), tiers.firstIndex { $0.name == chosen })
            case .name, .purpose:
                return ([], nil)
            }
        }

        /// Chooses the choice at `index` for a choice field.
        func choose(_ index: Int, for field: Field, app: ToyApp) {
            switch field {
            case .server:
                let servers = app.servers.shown
                guard servers.indices.contains(index) else { return }
                presenter.flow = .newChannel(server: servers[index].api.baseURL.absoluteString)
                setModel(nil)
                loadModels(app: app)
            case .model:
                let choices = selection.choices
                guard choices.indices.contains(index) else { return }
                setModel(selection.selecting("\(choices[index].provider)/\(choices[index].id)"))
            case .reasoning:
                guard let values = selection.selected?.supportedReasoningEfforts, values.indices.contains(index) else {
                    return
                }
                var model = model
                model?.options["reasoningEffort"] = .string(values[index])
                setModel(model)
            case .context:
                guard let tiers = selection.selected?.supportedContextTiers, tiers.indices.contains(index) else { return }
                var model = model
                model?.options["contextTier"] = .string(tiers[index].name)
                setModel(model)
            case .name, .purpose:
                break
            }
        }

        /// A reasoning effort as Edit Agent words it, such as "Extra High", which ToyBoxKit gives a model's own effort.
        private static func label(_ effort: String) -> String {
            ModelConfiguration(provider: "", name: "", options: ["reasoningEffort": .string(effort)]).reasoningLabel ?? effort
        }

        // MARK: Keys

        /// The fields the flow shows, in order. New Channel shows Server only with more than one, and Reasoning and
        /// Context show when the chosen model offers them.
        func fields(app: ToyApp) -> [Field] {
            var fields: [Field] = []
            if case .newChannel? = flow, app.servers.shown.count > 1 { fields.append(.server) }
            fields += [.name, .purpose, .model]
            if !(selection.selected?.supportedReasoningEfforts ?? []).isEmpty { fields.append(.reasoning) }
            if !(selection.selected?.supportedContextTiers ?? []).isEmpty { fields.append(.context) }
            return fields
        }

        /// Whether the form can be sent now: its entries are complete and valid, an edit changes something, nothing's
        /// on its way, and its channel is connected.
        func canSend(app: ToyApp) -> Bool {
            guard !presenter.isPending, let flow else { return false }
            let store = store(app)
            if flow.target != nil, store?.phase.isConnected != true { return false }
            return isMember ? memberForm.isSubmittable(in: store?.roster ?? []) : channelForm.isSubmittable
        }

        /// The form's keys: ⇥ and ⇧⇥ move between fields, ← and → step through a choice, Space opens its menu, Enter
        /// sends the form from any field, and Esc cancels it. A question takes Enter to delete and Esc to cancel.
        func press(_ key: Key, app: ToyApp) -> KeyPress.Result {
            guard let flow else { return .ignored }
            if flow.isDeletion { return pressInQuestion(key, flow: flow, app: app) }
            if let menu { return pressInMenu(key, menu: menu, app: app) }
            let fields = fields(app: app)
            let index = fields.firstIndex(of: field) ?? 0
            switch key {
            case Key(.tab),
                 Key(.down) where field.isChoice:
                field = fields[(index + 1) % fields.count]
            case Key(.tab, .shift),
                 Key(.up) where field.isChoice:
                field = fields[(index - 1 + fields.count) % fields.count]
            case Key(.left) where field.isChoice, Key(.right) where field.isChoice:
                let (labels, chosen) = choices(field, app: app)
                guard !labels.isEmpty else { break }
                let step = key == Key(.left) ? -1 : 1
                choose(((chosen ?? (step > 0 ? -1 : 0)) + step + labels.count) % labels.count, for: field, app: app)
            case Key(" ") where field.isChoice:
                menu = Menu(field: field, selected: choices(field, app: app).chosen ?? 0)
            case Key(.enter): send(app: app)
            case Key(.escape) where !presenter.isPending: close(app: app)
            default: return .ignored
            }
            return .handled
        }

        private func pressInMenu(_ key: Key, menu: Menu, app: ToyApp) -> KeyPress.Result {
            let shown = menuChoices(app: app)
            switch key {
            case Key(.down): self.menu?.selected = min(menu.selected + 1, max(0, shown.count - 1))
            case Key(.up): self.menu?.selected = max(menu.selected - 1, 0)
            case Key(.enter):
                if shown.indices.contains(menu.selected) { choose(shown[menu.selected].index, for: menu.field, app: app) }
                self.menu = nil
            case Key(.escape): self.menu = nil
            default: return .ignored
            }
            return .handled
        }

        /// The open menu's choices that match what's typed, best first, each with where it is among all of them.
        func menuChoices(app: ToyApp) -> [(index: Int, label: String, match: TextMatch)] {
            guard let menu else { return [] }
            return Array(choices(menu.field, app: app).labels.enumerated())
                .ranked(matching: menu.query, by: \.element)
                .map { ($0.element.offset, $0.element.element, $0.match) }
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
            presenter.channelForm = channelForm
            presenter.memberForm = memberForm
            Task {
                await presenter.save(on: catalog)
                guard presenter.flow == nil else { return }
                if let created = presenter.createdChannel?.target { app.open(created) }
                close(app: app)
            }
        }
    }
}
