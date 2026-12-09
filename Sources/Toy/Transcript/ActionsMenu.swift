import Starling

/// What you can do with the message you're on: a raised panel in a rounded border, each action with its key on its
/// left, and the one Enter does on the selection's fill with the accent's bar.
struct ActionsMenu: View {
    let menu: ChannelTranscript.Menu
    let context: TranscriptRow.Context

    var body: some View {
        let theme = context.theme
        let keys = menu.actions.map { ColumnWidth.of($0.label) }.max() ?? 1
        let titles = menu.actions.map { ColumnWidth.of($0.title) }.max() ?? 0
        // The bar's column and a space, the key, two spaces, the title and two spaces.
        let inner = 2 + keys + 2 + titles + 2
        VStack(alignment: .leading, spacing: 0) {
            Text("╭\(String(repeating: "─", count: inner))╮").foregroundStyle(theme.rule)
            ForEach(menu.actions.indices, id: \.self) { index in
                let action = menu.actions[index]
                HStack(spacing: 0) {
                    Text("│").foregroundStyle(theme.rule)
                    Selected(isSelected: index == menu.selected, context: context,
                             content: Text("  \(Text(action.label).bold())  \(title(action))").lineLimit(1)
                                 .frame(width: inner, alignment: .leading))
                    Text("│").foregroundStyle(theme.rule)
                }
            }
            Text("╰\(String(repeating: "─", count: inner))╯").foregroundStyle(theme.rule)
        }
        .background(theme.raise)
    }

    private func title(_ action: ChannelTranscript.Action) -> Text {
        action.isDestructive ? Text(action.title).foregroundStyle(context.theme.error) : Text(action.title)
    }
}
