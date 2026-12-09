import Starling
import ToyBoxClient

/// The status bar: the connection, as a fact rather than a screen, then the keys that matter where you are,
/// which drop from the end as the bar narrows. Under 25 rows it takes the top bar's totals at its far end.
struct StatusBar: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.copy) private var copy

    var body: some View {
        let summary = Summary(app.servers)
        let totals = Panes.isShort(rows: size.rows) ? TopBar.Totals(app.servers, open: app.openChannel, isCompact: true) : nil
        let totalsColumns = totals.map { $0.compactColumns > 0 ? $0.compactColumns + 2 : 0 } ?? 0
        HStack(spacing: 0) {
            Text(" ")
            switch summary.connection {
            case .connected: Text("\(Text("●").foregroundStyle(theme.finished)) ")
            case .connecting, .reconnecting: HStack(spacing: 0) { ProgressView().foregroundStyle(theme.secondary); Text(" ") }
            case .cannotConnect: Text("\(Text("!").bold().foregroundStyle(theme.error)) ")
            }
            Text(summary.words).foregroundStyle(summary.connection == .connecting ? theme.secondary : .default)
                .lineLimit(1).truncationMode(.tail)
            keys(fitting: size.columns - 4 - ColumnWidth.of(summary.words) - totalsColumns)
            Spacer(minLength: 0)
            if let totals, totalsColumns > 0 {
                totals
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
        let enter = app.focus.current == .overview ? app.transcript.flatMap { transcript in
            app.overview.enterWord(lines: Overview.lines(model: app.overview, app: app, store: transcript.store,
                                                         width: panes.overview, accent: theme.accent, theme: theme,
                                                         now: app.now(), copy: copy), app: app)
        } : nil
        var keys = back + open + Self.keys(for: app.focus.current, panes: panes, enter: enter)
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
    /// How the servers are connected: the least healthy one, the first of them in the list's order, in the
    /// Apple apps' sidebar footer's words.
    struct Summary {
        let connection: ChannelCatalogStore.Connection
        /// The server's name, or how many there are while every one is connected, and otherwise what the
        /// least healthy one is doing.
        let words: String

        init(_ servers: ChannelServers) {
            self.init(servers: servers.shown.map { ($0.name, $0.connection) })
        }

        init(servers: [(name: String, connection: ChannelCatalogStore.Connection)]) {
            let worst = servers.max { Self.severity($0.connection) < Self.severity($1.connection) }
            connection = worst?.connection ?? .connecting
            switch worst {
            case nil: words = "No server"
            case (let name, .connected)?: words = servers.count == 1 ? name : "\(servers.count) servers"
            case (let name, .connecting)?: words = "Connecting to \(name)…"
            case (let name, .reconnecting)?: words = "Reconnecting to \(name)…"
            case (let name, .cannotConnect)?: words = "Can't connect to \(name)"
            }
        }

        private static func severity(_ connection: ChannelCatalogStore.Connection) -> Int {
            switch connection {
            case .connected: 0
            case .connecting: 1
            case .reconnecting: 2
            case .cannotConnect: 3
            }
        }
    }
}
