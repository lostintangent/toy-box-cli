import Starling

/// A raised panel in a rounded rule border, which floats over the frame: the palette, the keys, the forms that manage
/// a channel, the viewer and a request beside the list. A title can sit in its top border, and marks in the secondary
/// ink can stand in its right border beside rows of the content, as a request's ↑ and ↓ say there's more.
struct Panel<Content: View>: View {
    let width: Int
    let title: String?
    /// Its fill, which is the raise unless it's a request's wash.
    let surface: Color?
    /// The marks in its right border, by the content's row.
    let marks: [Int: String]
    let content: Content

    @Environment(\.theme) private var theme

    init(width: Int, title: String? = nil, surface: Color? = nil, marks: [Int: String] = [:],
         @ViewBuilder content: () -> Content) {
        self.width = width
        self.title = title
        self.surface = surface
        self.marks = marks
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
                    Canvas { [marks, secondary = theme.secondary] region in
                        let style = region.style.foreground(rule)
                        for row in 0..<region.size.rows {
                            region.draw("│", at: Point(column: 0, row: row), style: style)
                            region.draw(marks[row] ?? "│", at: Point(column: region.size.columns - 1, row: row),
                                        style: marks[row] == nil ? style : region.style.foreground(secondary))
                        }
                    }
                }
            Text("╰\(String(repeating: "─", count: max(0, width - 2)))╯").foregroundStyle(rule)
        }
        .frame(width: width)
        .background(surface ?? theme.raise)
    }
}
