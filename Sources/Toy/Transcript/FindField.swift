import Starling
import ToyBoxClient

/// ⌃F's field, in the presence row's place on the raise: what you're finding, then where you are among its matches,
/// the keys that move between them, and how to close it. A search through older history shows its spinner once it
/// has run for 300 ms.
struct FindField: View {
    let model: ChannelTranscript.Model
    let focus: Focus<ToyApp.Focused>
    let isCompact: Bool
    /// Esc, which closes Find and gives the keyboard back.
    let close: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            Text("Find ").bold()
            TextField("Find", text: Bindable(model.find).query,
                      prompt: Text("Search this channel").foregroundStyle(theme.secondary))
                .textFieldStyle(.plain)
                .focused(focus, equals: .find)
                .onKeyPress { key in
                    guard key == Key(.escape) else { return model.press(inFind: key) }
                    close()
                    return .handled
                }
            HStack(spacing: 0) {
                status
                if !isCompact {
                    Text("   \(Text("↑↓").bold()) \(Text("match").foregroundStyle(theme.secondary))")
                    Text("   \(Text("⎋").bold()) \(Text("close").foregroundStyle(theme.secondary))")
                }
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, isCompact ? 1 : 2)
        .background(theme.raise)
    }

    @ViewBuilder private var status: some View {
        switch model.find.status(progressDelayElapsed: model.showsSearching) {
        case .hidden, .blank: EmptyView()
        case .progress:
            ProgressView().foregroundStyle(theme.secondary)
            Text(" Searching").foregroundStyle(theme.secondary)
        case .result(let label): Text(label).foregroundStyle(theme.secondary)
        case .incomplete: Text("\(Text("!").bold().foregroundStyle(theme.error)) Couldn't search older messages")
        }
    }
}
