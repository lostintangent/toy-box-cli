import Foundation
import Starling
import ToyBoxKit

/// The viewer: a message's picture as large as the terminal allows, on a raised panel over the dimmed frame, two
/// columns in from each side and a row in from the top and the status bar. Its header is the Mac's toolbar in a row:
/// who sent it, then its name, when it was sent and which of several it is, with `⎋ close` at the end. Where it draws
/// as an image it never grows past its own pixels, and as half blocks it fills the space.
struct Viewer: View {
    let app: ToyApp
    let shown: Model.Shown

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.capabilities) private var capabilities
    @Environment(\.cellPixels) private var cellPixels

    /// How long a picture loads before its spinner shows.
    static let patience: TimeInterval = 0.3

    var body: some View {
        // The frame above the status bar, less two columns a side and a row above and below.
        let width = max(12, size.columns - 4)
        let inner = width - 2
        // The space under the rule, less two columns a side and a row above and below.
        let space = Size(columns: max(1, inner - 4), rows: max(1, size.rows - 1 - 2 - 2 - 2 - 2))
        Panel(width: width) {
            header(width: inner - 2).padding(.horizontal, 1)
            Divider().foregroundStyle(theme.rule)
            picture(in: space).frame(width: inner, height: space.rows + 2)
        }
        .focused(app.focus, equals: .viewer)
        .onKeyPress { app.viewer.press($0, app: app) }
    }

    /// Who sent it in bold, then its name, or "Image" without one, when and which of several in the secondary ink, as
    /// in "signup-done.png · Today at 9:40 AM · 2 of 2", and `⎋ close`, which a click does too. Where the row runs
    /// short the time goes first, then the name is cut short, so who sent it, which one and `⎋ close` always show.
    private func header(width: Int) -> some View {
        let parts = shown.source.subtitleParts(index: shown.index, count: shown.pictures.count, now: app.now(),
                                               calendar: app.calendar)
        let name = "  \(shown.pictures[shown.index].displayName)"
        let position = parts.position.map { " · \($0)" } ?? ""
        let close = Text("\(Text("⎋").bold()) \(Text("close").foregroundStyle(theme.secondary))")
        let room = width - ColumnWidth.of(shown.source.sender) - 2 - ColumnWidth.of("⎋ close")
        let time = parts.sent.map { " · \($0)" }
            .flatMap { ColumnWidth.of(name + $0 + position) <= room ? $0 : nil } ?? ""
        return HStack(spacing: 0) {
            Text(shown.source.sender).bold().lineLimit(1).layoutPriority(2)
            Text(name).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail).layoutPriority(1)
            Text(time + position).foregroundStyle(theme.secondary).lineLimit(1).layoutPriority(2)
            Spacer(minLength: 2)
            close.layoutPriority(2).onTapGesture { app.viewer.close(app: app) }
        }
    }

    /// The picture centered in `space`, or once it's taken 300 ms to load, a spinner and its name where it will go.
    @ViewBuilder private func picture(in space: Size) -> some View {
        let attachment = shown.pictures[shown.index]
        let drawsImages = capabilities.kittyGraphics || capabilities.inlineImages
        if let picture = shown.loader.picture(attachment, box: space, cell: cellPixels ?? TerminalImage.usualCell,
                                              fills: !drawsImages) {
            Image(picture)
        } else {
            let due = shown.since.addingTimeInterval(Self.patience)
            TimelineView(.explicit([due])) { context in
                if context.date >= due {
                    HStack(spacing: 0) {
                        ProgressView().foregroundStyle(theme.secondary)
                        Text(" \(shown.pictures[shown.index].displayName)").foregroundStyle(theme.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}
