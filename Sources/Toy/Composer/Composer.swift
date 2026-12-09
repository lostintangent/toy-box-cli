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
                TextEditor(text: Bindable(model.draft).text, cursor: Bindable(model).cursor,
                           prompt: Text(placeholder).foregroundStyle(theme.secondary))
                .onKeyPress { key in model.press(key) == .handled ? .handled : onKey(key) }
                .onPaste { model.paste($0) }
                .focused(focus, equals: .composer)
                .frame(height: lines)
            }
                .padding(.horizontal, 2)
                .overlay(alignment: .leading) { SideRule().foregroundStyle(border) }
                .overlay(alignment: .trailing) { SideRule().foregroundStyle(border) }
            bottomEdge(border: border)
        }
        .popover(isPresented: mention != nil, arrowEdge: .top) {
            if let mention { MentionMenu(choices: mention.choices, selected: model.mentionIndex, columns: columns) }
        }
    }

    /// The draft's pictures above it as the transcript's file chips, two columns apart and wrapping, with
    /// `⌫ remove` after the last while the cursor is at the draft's start, where ⌫ removes it. A click removes any.
    @ViewBuilder private var attachments: some View {
        let attachments = model.draft.attachments
        if !attachments.isEmpty {
            let width = max(1, columns - 4)
            let removes = focus.current == .composer && model.cursor == 0
            let chips = attachments.map { (attachment: $0, width: min(width, Self.chipWidth($0))) }
            let rows = Self.wrapped(chips.map(\.width) + (removes ? [Self.removeWidth] : []), within: width)
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(rows[row], id: \.self) { index in
                        if index < chips.count {
                            chip(chips[index].attachment).frame(width: chips[index].width)
                        } else {
                            Text("\(Text("⌫").bold()) \(Text("remove").foregroundStyle(theme.secondary))")
                        }
                    }
                }
            }
        }
    }

    /// A picture attached to the draft, as a chip on the raise: `▤`, its name cut short in the middle, and its size.
    /// One that can't be read is red and led by `!`.
    private func chip(_ attachment: ComposerAttachment) -> some View {
        let unreadable = model.draft.isUnreadable(attachment)
        return HStack(spacing: 0) {
            Text(" \(Text(unreadable ? "!" : "▤").foregroundStyle(unreadable ? theme.error : theme.secondary)) ")
            Text(attachment.name).foregroundStyle(unreadable ? theme.error : .default).lineLimit(1).truncationMode(.middle)
            Text("  \(Self.size(attachment)) ").foregroundStyle(unreadable ? theme.error : theme.secondary).lineLimit(1)
        }
        .background(theme.raise)
        .onTapGesture { model.draft.removeAttachment(id: attachment.id) }
    }

    private static func size(_ attachment: ComposerAttachment) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(attachment.data.count), countStyle: .file)
    }

    private static func chipWidth(_ attachment: ComposerAttachment) -> Int {
        3 + ColumnWidth.of(attachment.name) + 2 + ColumnWidth.of(size(attachment)) + 1
    }

    private static let removeWidth = ColumnWidth.of("⌫ remove")

    /// The indices of items of these widths in rows no wider than `width`, two columns apart.
    static func wrapped(_ widths: [Int], within width: Int) -> [[Int]] {
        var rows: [[Int]] = []
        var used = 0
        for (index, itemWidth) in widths.enumerated() {
            if let last = rows.indices.last, used + 2 + itemWidth <= width {
                rows[last].append(index)
                used += 2 + itemWidth
            } else {
                rows.append([index])
                used = itemWidth
            }
        }
        return rows
    }

    /// The draft's lines at the field's width, or the placeholder's while it's empty, from 1 to 6, or to 3 under 25
    /// rows. A longer draft scrolls inside the field.
    private var lines: Int {
        let width = max(1, columns - 4)
        let text = model.draft.text.isEmpty ? placeholder : model.draft.text
        let wrapped = text.split(separator: "\n", omittingEmptySubsequences: false)
            .reduce(0) { $0 + max(1, (ColumnWidth.of($1) + width - 1) / width) }
        return min(Panes.isShort(rows: size.rows) ? 3 : 6, max(1, wrapped))
    }

    /// The web's words for what to write, naming the lead while a request waits on you.
    private var placeholder: String {
        if model.request != nil, let lead = model.store.roster.first { return "Reply to \(lead.name), or @mention an agent" }
        return "Message #\(model.store.state?.channel.name.lowercased().replacing(" ", with: "-") ?? model.store.id), or @mention an agent"
    }

    private func topEdge(border: Color) -> some View {
        let store = model.store
        let artifacts = store.artifacts.newestFirst
        let progress = store.tasks.progress
        let preview = Self.preview(store)
        let showsTray = !Panes.isShort(rows: size.rows)
        return HStack(spacing: 0) {
            Text("╭─").foregroundStyle(border)
            if showsTray, let newest = artifacts.first {
                Text(" \(Text("▤").foregroundStyle(theme.secondary)) \(newest.title)\(artifacts.count > 1 ? Text(" +\(artifacts.count - 1)").foregroundStyle(theme.secondary) : Text("")) ")
                    .lineLimit(1).truncationMode(.tail)
                    .onTapGesture { openArtifact(newest) }
                Text("─").foregroundStyle(border)
            }
            if showsTray, progress.total > 0 {
                let diff = store.tasks.diff.map { Text(" \(Overview.Diff($0, locale: locale).text(theme))") } ?? Text("")
                Text(" \(Text("Tasks").foregroundStyle(theme.secondary)) \(progress.done)/\(progress.total)\(diff) ")
                    .lineLimit(1)
                    .onTapGesture { showTasks() }
                Text("─").foregroundStyle(border)
            }
            if showsTray, let preview {
                Text(" \(Text(preview.title).underline().foregroundStyle(theme.link).link(preview.url.absoluteString)) ")
                    .lineLimit(1).truncationMode(.tail)
                Text("─").foregroundStyle(border)
            }
            Rule().foregroundStyle(border)
            Text("╮").foregroundStyle(border)
        }
    }

    /// The preview's address as the Mac names it, by its host, port and path.
    private static func preview(_ store: ChannelStore) -> (title: String, url: URL)? {
        guard let url = store.details?.preview.flatMap({ $0.kind == "url" ? $0.url.flatMap(store.api.resourceURL) : nil }),
              let host = url.host() else { return nil }
        return (host + (url.port.map { ":\($0)" } ?? "") + (url.path() == "/" ? "" : url.path()), url)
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
                    let names = AgentMentions.audienceLabel(for: audience, reachableCount: model.store.roster.count)
                    Text("\(Text("To").foregroundStyle(theme.secondary)) \(Text(names).bold())").lineLimit(1)
                        .truncationMode(.tail)
                }
                Text(" ").foregroundStyle(border)
            }
            Rule().foregroundStyle(border)
            if model.request != nil {
                Text(" \(Text("? Input needed").foregroundStyle(theme.waiting))").lineLimit(1).layoutPriority(1)
            }
            Text(" ╯").foregroundStyle(border)
        }
    }
}

/// The field's border at one side, a column of `│` as tall as the field.
private struct SideRule: View {
    var body: some View {
        Canvas { region in
            for row in 0..<region.size.rows { _ = region.draw("│", at: Point(column: 0, row: row)) }
        }
        .frame(width: 1)
    }
}

/// The agents a mention could be, above the composer: a raised panel in a rounded border, each with their tile, name
/// in bold and role in the secondary ink. The first is selected, and Tab or Enter completes the one you're on.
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
        VStack(alignment: .leading, spacing: 0) {
            Text("╭\(String(repeating: "─", count: inner))╮").foregroundStyle(theme.rule)
            ForEach(shown.indices, id: \.self) { index in
                let choice = shown[index]
                HStack(spacing: 0) {
                    Text("│").foregroundStyle(theme.rule)
                    HStack(spacing: 0) {
                        Text(index == selected ? "\(Text(Glyphs.cursor).foregroundStyle(theme.accent)) " : "  ")
                        tile(choice)
                        Text(" \(Text(choice.name).bold())  \(Text(choice.detail).foregroundStyle(theme.secondary))")
                            .lineLimit(1).truncationMode(.tail)
                    }
                    .frame(width: inner, alignment: .leading)
                    .background(index == selected ? theme.selection : theme.raise)
                    Text("│").foregroundStyle(theme.rule)
                }
            }
            Text("╰\(String(repeating: "─", count: inner))╯").foregroundStyle(theme.rule)
        }
        .background(theme.raise)
    }

    private func tile(_ choice: AgentMentions.Choice) -> Tile {
        if let agent = choice.agent { return Tile(agent, theme: theme) }
        return Tile(initial: choice.isCreate ? "+" : "@", fill: Color(hex: Tile.channelFill)!, ink: .rgb(255, 255, 255))
    }
}
