import Starling

/// The row you're on, in the transcript and the overview alike: the selection's fill across it, and the accent's bar
/// in its first column beside every line it covers. A row whose menu is open keeps the pointer's fill on its
/// `surface` instead, so you can see what the menu acts on.
struct Selected<Content: View>: View {
    let isSelected: Bool
    var isLit = false
    /// What the row sits on, the canvas by default, which the pointer's fill lights a step.
    var surface = Color.default
    let accent: Color
    let theme: Theme
    let content: Content

    var body: some View {
        if isSelected {
            content.background(theme.selection).overlay(alignment: .leading) { Bar().foregroundStyle(accent) }
        } else if isLit {
            content.background(theme.lit(surface))
        } else {
            content
        }
    }
}
