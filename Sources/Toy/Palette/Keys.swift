import Starling

/// The keys panel, which `?` opens: the keys that matter, grouped under Writing, Reading and Moving, each key in bold
/// and right-aligned to what it does. It has two columns from 90 columns and one below that, and sits centered over
/// everything dimmed until a key closes it.
struct Keys: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.capabilities) private var capabilities

    static let sections: [(title: String, keys: [(key: String, does: String)])] = [
        ("Writing", [("⏎", "Send"), ("⇧⏎", "New line"), ("1–4", "Answer the request"), ("@", "Mention an agent"),
                     ("⌃G", "Edit in $EDITOR")]),
        ("Reading", [("↑ ⎋", "Browse messages"), ("j k", "Move by message"), ("⌃J", "Jump to the latest"),
                     ("⌃R", "Jump to the request"), ("⌃F", "Find"), ("F2", "All or your messages")]),
        ("Moving", [("⌃K", "Commands"), ("← →", "Channels, messages, overview"), ("⌃B", "Show or hide channels"),
                    ("⌃O", "Show or hide the overview"), ("⌥↑ ⌥↓", "Previous, next channel"),
                    ("⌥N", "Next that needs you"), ("⌃C", "Quit, keeping the draft")]),
    ]

    var body: some View {
        let isWide = size.columns >= 90
        let column = 38
        // Each column, two columns apart, after a column of margin, inside the border and its padding.
        let width = isWide ? column * 2 + 7 : min(column + 5, size.columns - 4)
        let columns = isWide ? [Array(Self.sections.prefix(2)), [Self.sections[2]]] : [Self.sections]
        Panel(width: width, title: "Keys") {
            Text(" ")
            HStack(alignment: .top, spacing: 2) {
                ForEach(columns.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(columns[index].indices, id: \.self) { number in
                            let section = columns[index][number]
                            if number > 0 { Text(" ") }
                            Text(section.title).bold().foregroundStyle(theme.secondary)
                            ForEach(section.keys.indices, id: \.self) { row in
                                let key = section.keys[row]
                                let label = Glyphs.key(key.key, tmux: capabilities.tmux)
                                let pad = String(repeating: " ", count: max(0, 8 - ColumnWidth.of(label)))
                                Text("\(pad)\(Text(label).bold())  \(key.does)").lineLimit(1).truncationMode(.tail)
                            }
                        }
                    }
                    .frame(width: min(column, width - 5), alignment: .leading)
                }
            }
            .padding(.leading, 1)
            Text(" ")
        }
        .focused(app.focus, equals: .palette)
        .onKeyPress { _ in
            app.palette.close(app: app)
            return .handled
        }
    }

}
