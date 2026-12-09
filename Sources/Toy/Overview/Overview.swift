import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The overview: the open channel's purpose, folder and preview, then its team with each agent's status, its tasks
/// with their progress, its artifacts and its routines, as the web's channel pane lists them. It docks at the right
/// edge where there's room and slides over the transcript as a drawer where there isn't. It reads the channel's store
/// as it draws, so it holds nothing of the channel's.
struct Overview: View {
    let app: ToyApp
    let store: ChannelStore
    /// The pane's width, whose first column is its edge's rule.
    let width: Int

    @Environment(\.theme) private var theme

    var body: some View {
        let model = app.overview
        let accent = theme.accent(store.target.flatMap { app.servers.catalogs.first(at: $0.serverURL)?.accentColor })
        let lines = { (now: Date) in
            Self.lines(Context(store: store, disclosure: model.disclosure,
                               cursor: app.focus.current == .overview ? model.cursor : nil,
                               width: width, accent: accent, theme: theme, now: now,
                               locale: app.calendar.locale ?? .current))
        }
        HStack(alignment: .top, spacing: 0) {
            Divider().foregroundStyle(theme.rule)
            // Artifacts' ages read again at each minute, and only the rows whose words changed draw again.
            TimelineView(.everyMinute) { _ in
                List(lines(app.now())) { line in
                    if line.holdsCursor { line.onTapGesture { model.click(line, app: app) } } else { line }
                }
                .scrollPosition(model.scroll)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.panel)
        .focused(app.focus, equals: .overview)
        .onKeyPress { key in model.press(key, lines: lines(app.now()), app: app) }
    }
}
