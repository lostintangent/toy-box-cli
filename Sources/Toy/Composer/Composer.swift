import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The composer under the transcript: a field of 1 to 6 lines inside a rounded border, the server's accent while it
/// has the keyboard and the rule's color otherwise. The tray rides its top edge: the newest artifact with a count of
/// the rest, the tasks done with their diff, and the preview's address, each opening its thing. Its bottom edge says
/// who the message goes to, from the same rule delivery uses, or warns that its mentions match no one, and ends with
/// `? Input needed` while a request waits on you. The mention menu opens above it as you type `@`. Under 25 rows the
/// tray leaves and the field grows to 3 lines at most.
struct Composer: View {
    let model: Model
    let focus: Focus<ToyApp.Focused>
    let accent: Color
    /// The columns it spans, border to border.
    let columns: Int
    /// The locale the tray's numbers are written in.
    let locale: Locale
    /// Opens the newest artifact in the reader, from the tray.
    let openArtifact: (ChannelArtifact) -> Void
    /// Shows the tasks in the overview, from the tray.
    let showTasks: () -> Void
    /// Browses on the waiting request, from `? Input needed`, as ⌃R does.
    let revealRequest: () -> Void
    /// The keys the composer leaves alone, such as Esc.
    let onKey: (Key) -> KeyPress.Result

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        let border = focus.current == .composer ? accent : theme.rule
        let mention = focus.current == .composer ? model.mention : nil
        VStack(alignment: .leading, spacing: 0) {
            topEdge(border: border)
            VStack(alignment: .leading, spacing: 0) {
                attachments
                if let error = model.draft.error {
                    Text("\(Text("!").bold()) \(error)").foregroundStyle(theme.error).lineLimit(2)
                }
                TextField("Message", text: Bindable(model.draft).text, selection: Bindable(model).selection,
                          prompt: Text(placeholder).foregroundStyle(theme.secondary), axis: .vertical)
                .textFieldStyle(.plain)
                .onKeyPress { key in model.press(key) == .handled ? .handled : onKey(key) }
                .onPaste { model.paste($0) }
                .onChange(of: model.draft.hasContent, initial: true) { model.draftChanged() }
                .focused(focus, equals: .composer)
                // From one line to six, or to three under 25 rows, then scrolling.
                .lineLimit(1...(Panes.isShort(rows: size.rows) ? 3 : 6))
            }
                .padding(.horizontal, 2)
                .background {
                    Canvas { region in
                        let style = region.style.foreground(border)
                        for row in 0..<region.size.rows {
                            region.draw("│", at: Point(column: 0, row: row), style: style)
                            region.draw("│", at: Point(column: region.size.columns - 1, row: row), style: style)
                        }
                    }
                }
            bottomEdge(border: border)
        }
        // A click on the border, or anywhere else the field and the edges' own links aren't, gives the composer the
        // keyboard with the cursor at the draft's end.
        .onTapGesture {
            model.cursor = model.draft.text.count
            focus.current = .composer
        }
        // The field doesn't light under the pointer, though what's on its edges does.
        .hoverEffectDisabled()
        .popover(isPresented: mention != nil, arrowEdge: .top) {
            if let mention { MentionMenu(choices: mention.choices, selected: model.mentionIndex, columns: columns) }
        }
    }

    /// The draft's pictures above it as the transcript's file chips, two columns apart and wrapping, with
    /// `⌫ remove` after the last while the cursor is at the draft's start, where ⌫ removes it. A click removes any.
    @ViewBuilder private var attachments: some View {
        if !model.draft.attachments.isEmpty {
            Flow {
                ForEach(model.draft.attachments) { chip($0) }
                if focus.current == .composer, model.cursor == 0 {
                    Text("\(Text("⌫").bold()) \(Text("remove").foregroundStyle(.secondary))")
                }
            }
        }
    }

    /// A picture attached to the draft, as a chip on the raise: `▤`, its name cut short in the middle, and its size.
    /// One that can't be read is red and led by `!`.
    private func chip(_ attachment: ComposerAttachment) -> some View {
        let unreadable = model.draft.isUnreadable(attachment)
        let size = ByteCountFormatter.string(fromByteCount: Int64(attachment.data.count), countStyle: .file)
        return HStack(spacing: 0) {
            Text(" \(Text(unreadable ? "!" : "▤").foregroundStyle(unreadable ? theme.error : theme.secondary)) ")
            Text(attachment.name).foregroundStyle(unreadable ? theme.error : .default).lineLimit(1).truncationMode(.middle)
            Text("  \(size) ").foregroundStyle(unreadable ? theme.error : theme.secondary).lineLimit(1)
        }
        .onTapGesture { model.draft.removeAttachment(id: attachment.id) }
        .hoverEffectDisabled(false)
        .background(theme.raise)
    }

    /// The web's words for what to write, naming the lead while a request waits on you.
    private var placeholder: String {
        if model.isRequested, let lead = model.store.roster.first { return "Reply to \(lead.name), or @mention an agent" }
        return "Message #\(model.store.state?.channel.name.lowercased().replacing(" ", with: "-") ?? model.store.id), or @mention an agent"
    }

    /// The tray, one space in from the corners: the newest artifact and the preview from the left, and the tasks in
    /// the far corner, as `? Input needed` holds the bottom's. It never shows a stub: where it doesn't all fit it gives up
    /// the tasks' diff, then the preview, then the end of the artifact's title down to 16 columns, then the artifact, and
    /// the tasks last.
    private func topEdge(border: Color) -> some View {
        let store = model.store, tasks = store.tasks.progress.total > 0, isShort = Panes.isShort(rows: size.rows)
        return ViewThatFits {
            if !isShort {
                edge(border, artifact: .max, preview: true, tasks: tasks, diff: true)
                edge(border, artifact: .max, preview: true, tasks: tasks)
                edge(border, artifact: .max, tasks: tasks)
                edge(border, artifact: 16, tasks: tasks)
                edge(border, tasks: tasks)
            }
            edge(border)
        }
    }

    /// The top edge with what of the tray it's given: the newest artifact in at least `artifact` columns, or none for 0,
    /// the preview, the tasks done, and their diff.
    private func edge(_ border: Color, artifact: Int = 0, preview: Bool = false, tasks: Bool = false, diff: Bool = false)
        -> some View {
        let store = model.store, artifacts = store.artifacts.newestFirst, progress = store.tasks.progress
        let link = preview ? Preview(store.details, api: store.api) : nil, newest = artifact > 0 ? artifacts.first : nil
        let changes = diff ? store.tasks.diff.map { Overview.Diff($0, locale: locale) } : nil
        return HStack(spacing: 0) {
            Text("╭").foregroundStyle(border)
            // What fits takes its whole width, the left first, and the rule takes the rest.
            HStack(spacing: 0) {
                if let newest {
                    let width = ColumnWidth.of(newest.title), least = min(width, artifact)
                    Text(" \(Text("▤").foregroundStyle(.secondary)) ")
                    Text(newest.title).lineLimit(1).truncationMode(.tail)
                        .frame(minWidth: least, idealWidth: least, maxWidth: width)
                        .onTapGesture { openArtifact(newest) }
                        .hoverEffectDisabled(false)
                    if artifacts.count > 1 { Text(" +\(artifacts.count - 1)").foregroundStyle(.secondary) }
                    Text(" ")
                }
                if let link {
                    Text(newest == nil ? " " : "\(Text("─").foregroundStyle(border)) ")
                    Text(link.title).underline().foregroundStyle(theme.link).link(link.url.absoluteString).lineLimit(1)
                    Text(" ")
                }
            }
            .layoutPriority(2)
            Rule().foregroundStyle(border).frame(minWidth: 1)
            if tasks {
                let words = changes.map { Text(" \($0.text(theme))") } ?? Text("")
                Text(" \(Text("Tasks").foregroundStyle(.secondary)) \(progress.done)/\(progress.total)\(words) ")
                    .lineLimit(1).layoutPriority(1)
                    .onTapGesture { showTasks() }
                    .hoverEffectDisabled(false)
            }
            Text("╮").foregroundStyle(border)
        }
    }

    private func bottomEdge(border: Color) -> some View {
        let audience = model.audience
        return HStack(spacing: 0) {
            Text("╰").foregroundStyle(border)
            // Until the channel loads, nobody is known to reach, so the edge says nothing of who a draft goes to.
            if !model.store.roster.isEmpty {
                Text(" ").foregroundStyle(border)
                if audience.isEmpty {
                    Text("\(Text("!").bold()) No one will be notified").foregroundStyle(theme.waiting).lineLimit(1)
                } else {
                    // Up to three recipients' faces, as the Apple apps' audience pill shows them, and the names say
                    // the rest.
                    let names = AgentMentions.audienceLabel(for: audience, reachableCount: model.store.roster.count)
                    Stack(audience.prefix(3).map { Tile($0, theme: theme) }).layoutPriority(2)
                    Text(" \(Text("To").foregroundStyle(theme.secondary)) \(Text(names).bold())").lineLimit(1)
                        .truncationMode(.tail)
                }
                Text(" ").foregroundStyle(border)
            }
            Rule().foregroundStyle(border)
            if model.isRequested {
                Text(" \(Text("? Input needed").foregroundStyle(theme.waiting)) ").lineLimit(1).layoutPriority(1)
                    .onTapGesture { revealRequest() }
                    .hoverEffectDisabled(false)
            }
            Text("╯").foregroundStyle(border)
        }
    }
}

/// The agents a mention could be, above the composer: a panel, each with their tile, name in bold and role in the
/// secondary ink. The first is selected, and Tab or Enter completes the one you're on.
private struct MentionMenu: View {
    let choices: [AgentMentions.Choice]
    let selected: Int
    /// The most it may span, border to border: the composer's width, so a long role is cut short rather than
    /// wrapping the menu's border.
    let columns: Int

    @Environment(\.theme) private var theme

    var body: some View {
        let shown = Array(choices.prefix(6))
        let names = shown.map { ColumnWidth.of($0.name) }.max() ?? 0
        let details = shown.map { ColumnWidth.of($0.detail) }.max() ?? 0
        // The bar's column and a space, the tile and a space, the name, two spaces, the detail and two spaces.
        let inner = min(2 + 4 + names + 2 + details + 2, 72, columns - 2)
        Panel(width: inner + 2) {
            ForEach(shown.indices, id: \.self) { index in
                let choice = shown[index]
                HStack(spacing: 0) {
                    Text(index == selected ? "\(Text(Glyphs.cursor).foregroundStyle(theme.accent)) " : "  ")
                    tile(choice)
                    Text(" \(Text(choice.name).bold())  \(Text(choice.detail).foregroundStyle(theme.secondary))")
                        .lineLimit(1).truncationMode(.tail)
                }
                .frame(width: inner, alignment: .leading)
                .background(index == selected ? theme.selection : theme.raise)
            }
        }
    }

    private func tile(_ choice: AgentMentions.Choice) -> Tile {
        if let agent = choice.agent { return Tile(agent, theme: theme) }
        return Tile(initial: choice.isCreate ? "+" : "@", fill: Color(hex: Tile.channelFill)!, ink: .rgb(255, 255, 255))
    }
}
