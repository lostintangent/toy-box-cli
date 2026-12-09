import Starling
import ToyBoxClient

/// The status bar: the connection, as a fact rather than a screen, then the keys that matter where you are,
/// which drop from the end as the bar narrows. Under 25 rows it takes the top bar's place: while every server is
/// connected, the open channel's tile and name follow the `●`, a click on them opens the overview, and its far end
/// takes the top bar's total.
struct StatusBar: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.capabilities) private var capabilities

    var body: some View {
        let summary = Summary(app.servers)
        let isShort = Panes.isShort(rows: size.rows)
        let channel = isShort && summary.connection == .connected ? app.openListedChannel : nil
        let total = isShort ? TopBar.Total(app.servers, open: app.openChannel) : nil
        let totalColumns = total.map { $0.columns(isCompact: true) > 0 ? $0.columns(isCompact: true) + 2 : 0 } ?? 0
        HStack(spacing: 0) {
            Text(" ")
            switch summary.connection {
            case .connected: Text("\(Text("●").foregroundStyle(theme.finished)) ")
            case .connecting, .reconnecting: HStack(spacing: 0) { ProgressView().foregroundStyle(theme.secondary); Text(" ") }
            case .cannotConnect: Text("\(Text("!").bold().foregroundStyle(theme.error)) ")
            }
            if let channel {
                // As in the top bar it stands in for, a click opens the overview.
                HStack(spacing: 0) {
                    Tile(channel, picture: app.openCatalog.flatMap { Tile.Picture(channel, api: $0.api) })
                    Text(" \(Text(channel.name).bold())").lineLimit(1).truncationMode(.tail)
                }
                .onTapGesture { app.overview.toggle(isDocked: Panes(columns: size.columns).isOverviewDocked, app: app) }
            } else {
                Text(summary.words).foregroundStyle(summary.connection == .connecting ? theme.secondary : .default)
                    .lineLimit(1).truncationMode(.tail)
            }
            let named = channel.map { 4 + ColumnWidth.of($0.name) } ?? ColumnWidth.of(summary.words)
            keys(fitting: size.columns - 4 - named - totalColumns)
            Spacer(minLength: 0)
            if let total, totalColumns > 0 {
                total.drawn(isCompact: true)
                Text(" ")
            }
        }
        .background(theme.panel)
    }

    /// The keys that matter where you are: each key in bold ink and its word in the secondary ink, three columns
    /// apart, as many as fit in `columns`. Esc's key holds its place at the end where it closes something or goes
    /// back, and the keys before it drop instead.
    private func keys(fitting columns: Int) -> Text {
        var text = Text("")
        var width = 0
        let panes = Panes(columns: size.columns)
        // While only your messages show, the way back leads, so a narrow bar never drops it.
        let back = app.transcript?.filter == .yours ? [(key: "F2", word: "all messages")] : []
        // The reader's link opens with `o` too, since a click needs a modifier in some terminals.
        let open = app.focus.current == .reader && app.reader.opensElsewhere ? [(key: "o", word: "open")] : []
        // In the overview, Enter's word says what it does on the row you're on.
        let enter = app.focus.current == .overview ? app.overview.enterWord(app: app) : nil
        var keys = (back + open + Self.keys(for: app.focus.current, panes: panes, enter: enter))
            .map { (key: Glyphs.key($0.key, tmux: capabilities.tmux), word: $0.word) }
        let way = keys.firstIndex { $0.key == "⎋" && $0.word != "browse" }.map { keys.remove(at: $0) }
        func span(_ key: (key: String, word: String)) -> Int { 3 + ColumnWidth.of(key.key) + 1 + ColumnWidth.of(key.word) }
        let room = columns - (way.map(span) ?? 0)
        for key in keys {
            guard width + span(key) <= room else { break }
            width += span(key)
            text = Text("\(text)   \(Text(key.key).bold()) \(Text(key.word).foregroundStyle(theme.secondary))")
        }
        if let way, room >= 0 {
            text = Text("\(text)   \(Text(way.key).bold()) \(Text(way.word).foregroundStyle(theme.secondary))")
        }
        return text
    }

    private static func keys(for focused: ToyApp.Focused?, panes: Panes, enter: String?) -> [(key: String, word: String)] {
        switch focused {
        case .channelList?, nil:
            [("↑↓", "move"), ("⏎", "open"), ("/", "filter"), ("⌃N", "new")]
                + (panes.isChannelListDocked ? [("⌃B", "hide")] : [("⎋", "close")]) + [("⌃C", "quit")]
        case .channelListFilter?: [("↑↓", "move"), ("⏎", "open"), ("⎋", "clear")]
        case .transcript?: [("j k", "move"), ("⏎", "actions"), ("⌃J", "latest"), ("⎋", "write")]
        case .composer?: [("⏎", "send"), ("⇧⏎", "new line"), ("⌃K", "commands"), ("⌃G", "editor"), ("⎋", "browse")]
        // Find's field shows its own keys, and Enter's is the one it has no room for.
        case .find?: [("⏎", "next match")]
        case .reader?: [("↑↓", "scroll"), ("⎋", "back")]
        case .palette?: [("⎋", "close")]
        case .management?: [("⎋", "cancel")]
        case .overview?:
            [("↑↓", "move")] + (enter.map { [("⏎", $0)] } ?? [])
                + (panes.isOverviewDocked ? [("⌃O", "hide"), ("⎋", "back")] : [("⎋", "close")])
        }
    }
}

extension StatusBar {
    /// How the servers are connected, from the shared core's summary, which names the first of the least healthy:
    /// the only server's name, or how many there are, while every one is connected, and otherwise what the least
    /// healthy one is doing, in the Apple apps' footer's words.
    struct Summary {
        let connection: ChannelCatalogStore.Connection
        let words: String

        init(_ servers: ChannelServers) {
            self.init(servers: servers.shown.map { ($0.name, $0.connection, $0.phase.message) })
        }

        init(servers: [(name: String, connection: ChannelCatalogStore.Connection, failure: String?)]) {
            let summary = ChannelCatalogStore.Connection.Summary(servers: servers)
            connection = summary.connection
            words = switch summary.connection {
            case _ where servers.isEmpty: "No server"
            case .connected: servers.count == 1 ? servers[0].name : summary.title
            case .connecting, .reconnecting: summary.status + "…"
            case .cannotConnect: summary.status
            }
        }
    }
}
