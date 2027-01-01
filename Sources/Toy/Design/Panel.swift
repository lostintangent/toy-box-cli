import Starling

/// A raised panel in a rounded rule border, which floats over the frame: the palette, the keys, the forms that manage
/// a channel, the viewer and a channel's inbox beside the list. A title can sit in its top border.
struct Panel<Content: View>: View {
    let width: Int
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(width: width - 2, alignment: .leading)
            .border(title: title.map { Text($0) })
            .background(.fill)
    }
}
