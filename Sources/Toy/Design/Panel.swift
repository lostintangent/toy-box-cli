import Starling

/// A raised panel in a rounded rule border, which floats over the frame: the palette, the keys, the forms that manage
/// a channel and the viewer. A title can sit in its top border.
struct Panel<Content: View>: View {
    let width: Int
    let title: String?
    let content: Content

    @Environment(\.theme) private var theme

    init(width: Int, title: String? = nil, @ViewBuilder content: () -> Content) {
        self.width = width
        self.title = title
        self.content = content()
    }

    var body: some View {
        let rule = theme.rule
        let heading = title.map { Text("─\(Text(" \($0) ").bold().foregroundStyle(.default))") } ?? Text("")
        let headingWidth = title.map { ColumnWidth.of($0) + 3 } ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text("╭\(heading)\(String(repeating: "─", count: max(0, width - 2 - headingWidth)))╮").foregroundStyle(rule)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 1)
                .frame(width: width, alignment: .leading)
                .background(alignment: .leading) {
                    Canvas { region in
                        let style = region.style.foreground(rule)
                        for row in 0..<region.size.rows {
                            region.draw("│", at: Point(column: 0, row: row), style: style)
                            region.draw("│", at: Point(column: region.size.columns - 1, row: row), style: style)
                        }
                    }
                }
            Text("╰\(String(repeating: "─", count: max(0, width - 2)))╯").foregroundStyle(rule)
        }
        .frame(width: width)
        .background(theme.raise)
    }
}
