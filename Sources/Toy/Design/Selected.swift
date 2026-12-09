import Starling

/// The row you're on, in the transcript, the overview and a menu alike: the selection's fill across it, and the
/// accent's bar in its first column beside every line it covers.
struct Selected<Content: View>: View {
    let isSelected: Bool
    let accent: Color
    let theme: Theme
    let content: Content

    var body: some View {
        if isSelected {
            content.background(theme.selection).overlay(alignment: .leading) { Bar().foregroundStyle(accent) }
        } else {
            content
        }
    }
}
