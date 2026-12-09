import Starling
import ToyBoxClient
import ToyBoxKit

extension Management {
    /// New Channel, Edit Channel, Add Agent and Edit Agent as one form, in the Mac's words: a title with its subtitle,
    /// then Starling's form of the fields, in the accent of the channel's server. Under a field, ToyBoxKit's violation
    /// reads in red, or else its help. The footer sends, moves and cancels, and dims its send while the form can't be
    /// sent.
    struct Form: View {
        let app: ToyApp
        let model: Model
        let flow: ManagementFlow
        let width: Int

        @Environment(\.theme) private var theme

        var body: some View {
            let store = model.store(app)
            Panel(width: width) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(" ")
                    header(store: store).padding(.horizontal, 1)
                    Text(" ")
                    fields(store: store)
                        .tint(theme.accent(app.servers.catalogs.first(at: flow.server)?.accentColor))
                    Text(" ")
                    notices(store: store)
                    footer.padding(.horizontal, 1)
                    Text(" ")
                }
            }
        }

        /// The fields, with the model's a section of their own. The labels' column fits Reasoning and Context, which
        /// show only when the chosen model offers them, so the wells hold still when they come.
        private func fields(store: ChannelStore?) -> some View {
            let bindable = Bindable(model)
            let servers = app.servers.shown
            let choices = model.selection.choices
            let selected = model.selection.selected
            let purposePrompt = model.isMember ? "What this agent owns and how it works, including any persona."
                : "What should this team work toward? The lead reads this first."
            return Starling.Form(fitting: "Reasoning", "Context") {
                Section {
                    if showsServers {
                        Picker("Server", selection: Binding(get: { flow.server },
                                                            set: { model.choose(server: $0, app: app) })) {
                            ForEach(servers.indices, id: \.self) { Text(servers[$0].name).tag(servers[$0].api.baseURL.absoluteString) }
                        }
                        .focused(model.field, equals: .server)
                    }
                    LabeledContent("Name") {
                        TextField("Name", text: bindable.name, prompt: Text("Required").foregroundStyle(theme.secondary))
                        if let note = note(.name, store: store) { note.lineLimit(2) }
                    }
                    .focused(model.field, equals: .name)
                    LabeledContent(model.isMember ? "Role" : "Purpose") {
                        // Three lines, growing with what's typed to six, then scrolling.
                        TextField("Purpose", text: bindable.purpose, prompt: Text(purposePrompt).foregroundStyle(theme.secondary),
                                  axis: .vertical)
                            .lineLimit(3...6)
                        if let note = note(.purpose, store: store) { note.lineLimit(2) }
                    }
                    .focused(model.field, equals: .purpose)
                }
                Section {
                    Picker(model.isMember ? "Model" : "Lead model", selection: bindable.modelKey) {
                        ForEach(choices.indices, id: \.self) { Text(choices[$0].name).tag("\(choices[$0].provider)/\(choices[$0].id)") }
                    } currentValueLabel: {
                        Text(model.modelStatus)
                    }
                    .focused(model.field, equals: .model)
                    if let efforts = selected?.supportedReasoningEfforts, !efforts.isEmpty {
                        Picker("Reasoning", selection: bindable.reasoning) {
                            ForEach(efforts, id: \.self) { Text(ModelConfiguration.reasoningLabel($0)).tag($0) }
                        }
                        .focused(model.field, equals: .reasoning)
                    }
                    if let tiers = selected?.supportedContextTiers, !tiers.isEmpty {
                        Picker("Context", selection: bindable.context) {
                            ForEach(tiers.indices, id: \.self) { Text(tiers[$0].label).tag(tiers[$0].name) }
                        }
                        .focused(model.field, equals: .context)
                    }
                    if case .editChannel = flow {
                        let directory = model.presenter.channelForm.channel?.directory ?? ""
                        Text("\(Text("Working directory").foregroundStyle(theme.secondary))  \(directory.isEmpty ? Text("None").foregroundStyle(theme.secondary) : Text(directory))")
                            .lineLimit(1).truncationMode(.middle).padding(.horizontal, 1)
                    }
                } footer: {
                    if let help = modelHelp { Text(help).foregroundStyle(theme.secondary) }
                }
            }
        }

        /// New Channel offers a server only when there's more than one.
        private var showsServers: Bool {
            guard case .newChannel = flow else { return false }
            return app.servers.shown.count > 1
        }

        private func header(store: ChannelStore?) -> some View {
            let isEdit = switch flow {
            case .editChannel, .editMember: true
            default: false
            }
            let channel = store?.details?.name ?? "the channel"
            let member = model.presenter.memberForm.member
            let (title, subtitle): (String, String?) = switch flow {
            case .newChannel: ("New Channel", "The lead starts right away and adds specialists as needed.")
            case .editChannel: ("Edit Channel", nil)
            case .addMember: ("Add Agent", "Joins \(channel) and starts onboarding right away.")
            default: ("Edit \(member?.name ?? "Agent")", "Member of \(channel)")
            }
            return VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    if isEdit, let member {
                        Tile(member, theme: theme)
                        Text(" ")
                    } else if isEdit, let target = flow.target, let channel = app.servers.catalogs.listed(target) {
                        Tile(channel)
                        Text(" ")
                    }
                    Text(title).bold()
                }
                if let subtitle { Text(subtitle).foregroundStyle(theme.secondary) }
            }
        }

        /// What's wrong with a field, in red after `!`, or else what it means, in the secondary ink.
        private func note(_ field: Model.Field, store: ChannelStore?) -> Text? {
            let (violation, help): (String?, String?) = switch field {
            case .name where model.isMember:
                (model.presenter.memberForm.nameViolation(in: store?.roster ?? []), model.presenter.memberForm.identityHelp)
            case .name: (model.presenter.channelForm.nameViolation, nil)
            case .purpose:
                (model.isMember ? model.presenter.memberForm.roleViolation : model.presenter.channelForm.purposeViolation, nil)
            default: (nil, nil)
            }
            if let violation { return Text("\(Text("!").bold()) \(Text(violation))").foregroundStyle(theme.error) }
            return help.map { Text($0).foregroundStyle(theme.secondary) }
        }

        /// What the model field's choice means, or why its models aren't here.
        private var modelHelp: String? {
            if let error = model.modelsError { return error }
            if model.models != nil, model.selection.choices.isEmpty { return "No models are available for this provider." }
            return switch flow {
            case .editChannel: "Only the lead can change the directory. Model changes apply the next time the lead works."
            case .editMember: model.presenter.memberForm.member.map {
                "Model changes apply the next time \($0.name) works. Its history is kept."
            }
            default: nil
            }
        }

        /// A failure that kept what you typed, or why the form can't be sent while its channel is away.
        @ViewBuilder
        private func notices(store: ChannelStore?) -> some View {
            if let store, store.phase.isUnavailable {
                Text(store.phase == .deleted ? "This channel was deleted."
                     : "Your edits are kept. Save them when the channel connects.")
                    .foregroundStyle(theme.secondary).padding(.horizontal, 1)
                Text(" ")
            }
            if let error = model.presenter.error {
                Text("\(Text("!").bold()) \(Text(error))").foregroundStyle(theme.error).padding(.horizontal, 1)
                Text(" ")
            }
        }

        /// Send, the field's own keys, and cancel. Send dims while the form can't be sent, and becomes a spinner while
        /// it's on its way.
        private var footer: some View {
            let (send, sending): (String, String) = switch flow {
            case .newChannel: ("create", "Creating…")
            case .addMember: ("add", "Adding…")
            default: ("save", "Saving…")
            }
            let canSend = model.canSend(app: app)
            let fieldKeys = switch model.field.current {
            case .name?: [("⇥", "next")]
            case .purpose?: [("⇧⏎", "new line"), ("⇥", "next")]
            default: [("← →", "choose"), ("space", "list")]
            }
            var keys = Text("")
            for (key, word) in fieldKeys + [("⎋", "cancel")] {
                keys = Text("\(keys)   \(Text(key).bold()) \(Text(word).foregroundStyle(theme.secondary))")
            }
            return HStack(spacing: 0) {
                if model.presenter.isPending {
                    ProgressView().foregroundStyle(theme.secondary)
                    Text(" \(sending)").foregroundStyle(theme.secondary)
                } else {
                    Text("\(Text("⏎").bold()) \(send)").foregroundStyle(canSend ? .default : theme.secondary)
                }
                keys.lineLimit(1)
            }
        }
    }
}
