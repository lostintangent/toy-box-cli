import Starling
import ToyBoxKit

/// The palette: one search across every channel on every server, every action, and the open channel's artifacts,
/// agents and tasks. It's a panel 72 columns wide or the width less 4, centered with its top
/// at 14% of the height, over everything dimmed. Its field leads with `›` in the accent, its rows sit under headings
/// for their groups with the matched letters in bold, and the selection wears the selection's fill and the accent's
/// bar.
struct Palette: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.capabilities) private var capabilities

    var body: some View {
        let width = min(72, size.columns - 4)
        let top = max(1, size.rows * 14 / 100)
        let items = items(top: top)
        let model = app.palette
        let query = model.query ?? ""
        let accent = theme.accent(app.openCatalog?.accentColor)
        Panel(width: width) {
            HStack(spacing: 0) {
                Text(" \(Text("›").bold().foregroundStyle(accent)) ")
                TextEditor(text: Binding(get: { model.query ?? "" }, set: { model.query = $0 }),
                           prompt: Text("Channels, actions, artifacts, agents and tasks").foregroundStyle(theme.secondary))
                    .focused(app.focus, equals: .palette)
            }
            Divider().foregroundStyle(theme.rule)
            if items.isEmpty {
                Text("No matches").foregroundStyle(theme.secondary).frame(maxWidth: .infinity)
            }
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                if index == 0 || items[index - 1].group != item.group {
                    Text(" \(item.group.rawValue)").bold().foregroundStyle(theme.secondary)
                }
                Row(item: item, isSelected: index == model.selected, isEmpty: query.isEmpty, accent: accent,
                    theme: theme)
                    .onTapGesture { model.perform(item, app: app) }
            }
            Text(" ")
            Text(" \(key("↑↓")) choose   \(key("⏎")) open   \(key("⎋")) close").foregroundStyle(theme.secondary)
        }
        .onKeyPress { key in model.press(key, items: items, app: app) }
        .padding(.top, top)
    }

    /// The rows that fit between the panel's top and the screen's foot, at least four and at most twelve, counting
    /// the field, its rule, the headings, the footer and the borders.
    private func items(top: Int) -> [Item] {
        let rows = max(4, min(12, size.rows - top - 8))
        var items = Model.items(app.palette.query ?? "", app: app, panes: Panes(columns: size.columns), theme: theme,
                                tmux: capabilities.tmux, rows: rows)
        // A heading takes a row too.
        while items.count + Set(items.map(\.group)).count > rows + 2, !items.isEmpty { items.removeLast() }
        return items
    }

    private func key(_ key: String) -> Text { Text(key).bold().foregroundStyle(.default) }

    /// One thing the palette offers: its avatar or glyph, its title with the matched letters bold, and its detail at
    /// the end.
    private struct Row: View {
        let item: Item
        let isSelected: Bool
        /// Whether nothing's typed, when the selected row's title is bold.
        let isEmpty: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            let surface = isSelected ? theme.selection : theme.raise
            HStack(spacing: 0) {
                Text(isSelected ? Glyphs.cursor : " ").foregroundStyle(accent)
                Text(" ")
                switch item.icon {
                case .channel(let channel): Tile(channel)
                case .agent(let agent): Tile(agent, theme: theme)
                case .glyph(let glyph, let ink): Text(" \(glyph) ").foregroundStyle(ink ?? theme.secondary)
                }
                Text(" ")
                Text(item.title, highlighting: item.match).bold(isEmpty && isSelected).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 2)
                item.detail.lineLimit(1).truncationMode(.tail).layoutPriority(1)
                Text(" ")
            }
            .background(surface)
        }
    }
}
