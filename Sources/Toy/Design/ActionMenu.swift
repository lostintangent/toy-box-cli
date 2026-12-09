import Starling

/// What you can do with the row you're on, in a `Panel` under it, in the transcript and the overview alike: each
/// action's key in bold, the destructive ones in red, and the one Enter does on the selection's fill with the
/// accent's bar. A click on an action does it.
struct ActionMenu: View, Equatable {
    let actions: [(key: String, title: String, isDestructive: Bool)]
    let selected: Int
    let accent: Color
    let theme: Theme
    /// Does the action at an index.
    let choose: @MainActor (Int) -> Void

    var body: some View {
        let keys = actions.map { ColumnWidth.of($0.key) }.max() ?? 1
        let titles = actions.map { ColumnWidth.of($0.title) }.max() ?? 0
        Panel(width: 2 + keys + 2 + titles + 2 + 2) {
            ForEach(actions.indices, id: \.self) { index in
                let action = actions[index]
                let isSelected = index == selected
                let title = Text(action.title).foregroundStyle(action.isDestructive ? theme.error : .default)
                Text("\(Text(isSelected ? Glyphs.cursor : " ").foregroundStyle(accent)) \(Text(action.key).bold())  \(title)")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(isSelected ? theme.selection : theme.raise)
                    .onTapGesture { choose(index) }
            }
        }
    }

    static func == (lhs: ActionMenu, rhs: ActionMenu) -> Bool {
        lhs.actions.map(\.title) == rhs.actions.map(\.title) && lhs.selected == rhs.selected && lhs.accent == rhs.accent
            && lhs.theme == rhs.theme
    }
}
