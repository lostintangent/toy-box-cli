import Starling
import ToyBoxClient
import ToyBoxKit

extension Management {
    /// New Channel, Edit Channel, Add Agent and Edit Agent as one form, in the Mac's words: a title with its subtitle,
    /// then each field's label in a column as wide as the longest, beside a well of the canvas's color. The field
    /// you're on has its label in ink and the accent's bar at the panel's edge. Under a field, ToyBoxKit's violation
    /// reads in red, or else its help. The footer sends, moves and cancels, and dims its send while the form can't be
    /// sent.
    struct Form: View {
        let app: ToyApp
        let model: Model
        let flow: ManagementFlow
        let width: Int

        @Environment(\.theme) private var theme

        private static let labelColumn = 12

        var body: some View {
            let accent = theme.accent(app.servers.catalogs.first(at: flow.server)?.accentColor)
            let store = model.store(app)
            let fields = model.fields(app: app)
            Panel(width: width) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(" ")
                    header(store: store).padding(.horizontal, 1)
                    Text(" ")
                    ForEach(fields.indices, id: \.self) { index in
                        let field = fields[index]
                        if field == .model { Text(" ") }
                        row(field, store: store, accent: accent)
                    }
                    if case .editChannel = flow {
                        let directory = model.presenter.channelForm.channel?.directory ?? ""
                        Text("\(Text("Working directory").foregroundStyle(theme.secondary))  \(directory.isEmpty ? Text("None").foregroundStyle(theme.secondary) : Text(verbatim: directory))")
                            .lineLimit(1).truncationMode(.middle).padding(.horizontal, 1)
                    }
                    if let help = modelHelp {
                        Text(verbatim: help).foregroundStyle(theme.secondary).padding(.leading, Self.labelColumn + 1)
                            .padding(.trailing, 1)
                    }
                    Text(" ")
                    notices(store: store)
                    footer.padding(.horizontal, 1)
                    Text(" ")
                }
            }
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
                if let subtitle { Text(verbatim: subtitle).foregroundStyle(theme.secondary) }
            }
        }

        /// A field's row: the accent's bar while it has the keyboard, its label, its well, and under it what's wrong
        /// with it or what it means.
        private func row(_ field: Model.Field, store: ChannelStore?, accent: Color) -> some View {
            let isOn = model.field == field
            let note = note(field, store: store)
            return VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    Text(isOn ? Glyphs.cursor : " ").foregroundStyle(accent)
                    Text(label(field)).foregroundStyle(isOn ? .default : theme.secondary)
                        .frame(width: Self.labelColumn, alignment: .leading)
                    well(field, isOn: isOn)
                    Text(" ")
                }
                if let note {
                    HStack(spacing: 0) {
                        Text(String(repeating: " ", count: Self.labelColumn + 1))
                        note.lineLimit(2)
                        Text(" ")
                    }
                }
            }
            .onTapGesture { model.field = field }
        }

        private func label(_ field: Model.Field) -> String {
            switch field {
            case .server: "Server"
            case .name: "Name"
            case .purpose: model.isMember ? "Role" : "Purpose"
            case .model: model.isMember ? "Model" : "Lead model"
            case .reasoning: "Reasoning"
            case .context: "Context"
            }
        }

        /// A text field to type in, or a choice with `▾` at its end, on the canvas's color.
        @ViewBuilder
        private func well(_ field: Model.Field, isOn: Bool) -> some View {
            switch field {
            case .name:
                editor(model.name, prompt: "Required", isOn: isOn)
                    .background(.default)
            case .purpose:
                let prompt = model.isMember ? "What this agent owns and how it works, including any persona."
                    : "What should this team work toward? The lead reads this first."
                // Three lines, growing with what's typed to six, then scrolling.
                let lines = model.purpose.text.wrapped(toWidth: max(1, width - Self.labelColumn - 6)).count
                editor(model.purpose, prompt: prompt, isOn: isOn)
                    .frame(height: min(6, max(3, lines)), alignment: .topLeading)
                    .background(.default)
            default:
                HStack(spacing: 0) {
                    Text(verbatim: " " + choice(field)).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 1)
                    Text("▾ ").foregroundStyle(theme.secondary)
                }
                .background(.default)
                .popover(isPresented: model.menu?.field == field, arrowEdge: .bottom) { menu(field) }
            }
        }

        private func editor(_ text: EditableText, prompt: String, isOn: Bool) -> some View {
            // A field's prompt is one line, so it's cut short with `…` where the well ends: the panel's border and
            // margin, the bar, the label, and a space each side of the field.
            let room = max(1, width - 4 - 1 - Self.labelColumn - 2)
            let prompt = Text(ColumnWidth.of(prompt) > room ? String(prompt.prefix(room - 1)) + "…" : prompt)
                .foregroundStyle(theme.secondary)
            return HStack(spacing: 0) {
                Text(" ")
                if isOn {
                    TextEditor(text, prompt: prompt).focused(app.focus, equals: .management)
                } else {
                    TextEditor(text, prompt: prompt)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        /// What a choice field shows: the chosen one, or why there's none.
        private func choice(_ field: Model.Field) -> String {
            let (labels, chosen) = model.choices(field, app: app)
            if let chosen { return labels[chosen] }
            if field == .model {
                if let model = model.model { return "\(model.name) (current)" }
                if model.modelsError != nil { return "Couldn't Load" }
                return model.models == nil ? "Loading…" : "Choose a Model"
            }
            return ""
        }

        /// A choice's menu, under its well, narrowed by what's typed.
        private func menu(_ field: Model.Field) -> some View {
            let choices = model.menuChoices(app: app)
            let selected = model.menu?.selected ?? 0
            return Panel(width: max(24, width - Self.labelColumn - 4)) {
                if let query = model.menu?.query {
                    HStack(spacing: 0) {
                        Text(" ")
                        TextEditor(query, prompt: Text("Filter").foregroundStyle(theme.secondary))
                            .focused(app.focus, equals: .management)
                    }
                }
                ForEach(choices.indices, id: \.self) { index in
                    let isSelected = index == selected
                    Text("\(Text(isSelected ? Glyphs.cursor : " ").foregroundStyle(theme.accent)) \(Text(choices[index].label, highlighting: choices[index].match))")
                        .lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isSelected ? theme.selection : theme.raise)
                }
            }
            .padding(.leading, Self.labelColumn + 1)
        }

        /// What's wrong with a field, in red after `!`, or else what it means, in the secondary ink.
        private func note(_ field: Model.Field, store: ChannelStore?) -> Text? {
            let (violation, help): (String?, String?) = switch field {
            case .name where model.isMember:
                (model.memberForm.nameViolation(in: store?.roster ?? []), model.memberForm.identityHelp)
            case .name: (model.channelForm.nameViolation, nil)
            case .purpose: (model.isMember ? model.memberForm.roleViolation : model.channelForm.purposeViolation, nil)
            default: (nil, nil)
            }
            if let violation { return Text("\(Text("!").bold()) \(Text(verbatim: violation))").foregroundStyle(theme.error) }
            return help.map { Text(verbatim: $0).foregroundStyle(theme.secondary) }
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
                Text("\(Text("!").bold()) \(Text(verbatim: error))").foregroundStyle(theme.error).padding(.horizontal, 1)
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
            let fieldKeys = switch model.field {
            case .name: [("⇥", "next")]
            case .purpose: [("⇧⏎", "new line"), ("⇥", "next")]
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
