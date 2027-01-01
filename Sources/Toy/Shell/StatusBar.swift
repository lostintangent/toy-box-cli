import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The status bar, the frame's last row: the channel list's toggle, the connection and the open channel, the keys that
/// matter where you are, which drop from the end as the bar narrows, the Inbox across every server, and the overview's
/// toggle. Each toggle pictures its pane beside its key, its half filled while the pane shows and an empty
/// `□` while it's hidden, and a click only shows or hides it, where the key moves the keyboard first. The toggles
/// never drop.
struct StatusBar: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size
    @Environment(\.capabilities) private var capabilities

    var body: some View {
        // What Check for Updates… said stops showing once its time is up.
        TimelineView(.explicit(app.update.until.map { [$0] } ?? [])) { context in bar(at: context.date) }
    }

    private func bar(at date: Date) -> some View {
        let summary = Summary(app.servers)
        let panes = Panes(columns: size.columns, widths: app.widths)
        let channel = summary.connection == .connected ? app.openListedChannel : nil
        let isYours = app.transcript?.filter == .yours
        let isCompact = size.columns < 100
        let inbox = InboxMark(Inboxes.shown(app), isCompact: isCompact)
        let listKey = Glyphs.key("⌃B", tmux: capabilities.tmux)
        let showsList = panes.isChannelListDocked ? !app.channelList.isHiddenWhenDocked : app.drawer == .channelList
        let showsOverview = app.transcript != nil
            && (panes.isOverviewDocked ? !app.overview.isHiddenWhenDocked : app.drawer == .overview)
        // The list's toggle and three columns, and at the other end three columns, the Inbox and three more, and the
        // overview's toggle and its column.
        let ends = 1 + 2 + ColumnWidth.of(listKey) + 3 + 3 + ColumnWidth.of("⌃O") + 3
            + (inbox.attention != nil ? inbox.columns + 3 : 0)
        // While every server is connected the bar names none of them, however many there are.
        let words = summary.connection == .connected && !app.servers.shown.isEmpty ? "" : summary.words
        // The connection's mark and a column, then the channel's tile, a column and its name, or the servers' words.
        let named = 2 + (channel.map { 4 + ColumnWidth.of($0.name) + (isYours ? 17 : 0) } ?? ColumnWidth.of(words))
        return HStack(spacing: 0) {
            // The corner cell counts as the toggle, so a click flung at the corner lands on it.
            HStack(spacing: 0) {
                Text(" ")
                toggle(showsList ? "◧" : "□", isShown: showsList, key: listKey, keyFirst: false)
            }
            .onTapGesture { app.channelList.showOrHide(isDocked: panes.isChannelListDocked, app: app) }
            Text("   ")
            switch summary.connection {
            case .connected: Text("\(Text("●").foregroundStyle(theme.finished)) ")
            case .connecting, .reconnecting: HStack(spacing: 0) { ProgressView().foregroundStyle(theme.secondary); Text(" ") }
            case .cannotConnect: Text("\(Text("!").bold().foregroundStyle(theme.error)) ")
            }
            if let channel {
                // A click on the channel opens the overview, as ⌃O does.
                HStack(spacing: 0) {
                    Tile(channel, picture: app.openCatalog.flatMap { Tile.Picture(channel, api: $0.api) })
                    Text(" \(Text(channel.name).bold())").lineLimit(1).truncationMode(.tail)
                    if isYours {
                        Text("  \(Text("⇄").foregroundStyle(theme.secondary)) Your Messages").lineLimit(1).truncationMode(.tail)
                    }
                }
                .onTapGesture { app.overview.showOrHide(isDocked: panes.isOverviewDocked, app: app) }
            } else if !words.isEmpty {
                Text(words).foregroundStyle(summary.connection == .connecting ? theme.secondary : .default)
                    .lineLimit(1).truncationMode(.tail)
            }
            let update = app.update.shown(at: date)
            keys(fitting: size.columns - ends - named - (update.map { Self.width(of: $0, isCompact: isCompact) + 3 } ?? 0))
            Spacer(minLength: 0)
            if let update {
                report(update, isCompact: isCompact).lineLimit(1).truncationMode(.tail)
                Text("   ")
            }
            if inbox.attention != nil {
                // A click opens the first channel in the Inbox's order as its row's inbox.
                inbox.onTapGesture { app.channelList.openInbox(isDocked: panes.isChannelListDocked, app: app) }
                Text("   ")
            }
            toggle(showsOverview ? "◨" : "□", isShown: showsOverview, key: "⌃O", keyFirst: true)
                .onTapGesture { app.overview.showOrHide(isDocked: panes.isOverviewDocked, app: app) }
            Text(" ")
        }
        .background(theme.panel)
    }

    /// What Check for Updates… is doing, in `toy update`'s words. Once an update is in, `↻ Restart` starts it, and
    /// under 100 columns it's all that shows.
    @ViewBuilder private func report(_ state: Update.State, isCompact: Bool) -> some View {
        switch state {
        case .checking: spinning("Checking for updates…")
        case .updating(let version): spinning("Updating to \(version)…")
        case .restarting: spinning("Restarting…")
        case .upToDate:
            Text("\(Text("✓").foregroundStyle(theme.finished)) \(Text("toy \(ToyApp.version) is up to date").foregroundStyle(theme.secondary))")
        case .installed(let version):
            HStack(spacing: 0) {
                if !isCompact { Text("Updated to \(version)   ") }
                Text("↻ Restart").bold().onTapGesture { app.update.restart(on: app.openChannel) }
            }
        case .homebrews: Text("Homebrew updates this toy: brew upgrade toy")
        case .failed(let version): failure(version.map { "Couldn't update to \($0)" } ?? "Couldn't check for updates")
        case .restartFailed: failure("Couldn't restart")
        }
    }

    private func spinning(_ words: String) -> some View {
        HStack(spacing: 0) {
            ProgressView().foregroundStyle(theme.secondary)
            Text(" \(words)").foregroundStyle(theme.secondary)
        }
    }

    private func failure(_ words: String) -> Text {
        Text("\(Text("!").bold().foregroundStyle(theme.error)) \(words)")
    }

    /// The columns `report` takes.
    private static func width(of state: Update.State, isCompact: Bool) -> Int {
        switch state {
        case .checking: 2 + ColumnWidth.of("Checking for updates…")
        case .updating(let version): 2 + ColumnWidth.of("Updating to \(version)…")
        case .restarting: 2 + ColumnWidth.of("Restarting…")
        case .upToDate: 2 + ColumnWidth.of("toy \(ToyApp.version) is up to date")
        case .installed(let version): (isCompact ? 0 : ColumnWidth.of("Updated to \(version)   ")) + ColumnWidth.of("↻ Restart")
        case .homebrews: ColumnWidth.of("Homebrew updates this toy: brew upgrade toy")
        case .failed(let version): 2 + ColumnWidth.of(version.map { "Couldn't update to \($0)" } ?? "Couldn't check for updates")
        case .restartFailed: 2 + ColumnWidth.of("Couldn't restart")
        }
    }

    /// A pane's toggle: its picture, in ink while the pane shows and in the secondary ink while it's hidden, beside
    /// its key in bold.
    private func toggle(_ picture: String, isShown: Bool, key: String, keyFirst: Bool) -> Text {
        let picture = Text(picture).foregroundStyle(isShown ? .default : theme.secondary)
        let key = Text(key).bold()
        return keyFirst ? Text("\(key) \(picture)") : Text("\(picture) \(key)")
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
        // In the overview and the list, Enter's word says what it does on the row you're on.
        let enter = switch app.focus.current {
        case .overview?: app.overview.enterWord(app: app)
        case .channelList?: app.channelList.enterWord(app: app)
        default: String?.none
        }
        // Browsing names what the message you're on has: pictures to view, and an agent to reply to.
        let actions = app.focus.current == .transcript
            ? app.transcript?.selectedActions(views: capabilities.colorDepth > .ansi).map(\.kind) ?? [] : []
        let message = (views: actions.contains { if case .view = $0 { true } else { false } },
                       replies: actions.contains { if case .reply = $0 { true } else { false } })
        // The arrows name only the panes they reach.
        let reaches = (list: app.reaches(.channelList, panes: panes), overview: app.reaches(.overview, panes: panes))
        // An open menu has the keyboard wherever it opened, its rows show their own keys, and Enter does the one you're on.
        let showsMenu = app.transcript?.showsMenu == true || app.overview.menu != nil || app.channelList.menu != nil
        var keys = (back + open + (showsMenu ? [("↑↓", "choose"), ("⎋", "close")]
                                             : Self.keys(for: app.focus.current, panes: panes, enter: enter, message: message,
                                                         pictures: app.viewer.shown?.pictures.count ?? 0,
                                                         writes: app.composer != nil, reaches: reaches,
                                                         isEmpty: app.composer?.isEmpty == true,
                                                         opensInbox: app.channelList.opensInbox(app: app),
                                                         inbox: app.channelList.inbox.keys(app: app))))
            .map { (key: Glyphs.key($0.key, tmux: capabilities.tmux), word: $0.word) }
        // While a chip's reactors are open, Esc closes them.
        if app.transcript?.reactors != nil, [.composer, .transcript].contains(app.focus.current) {
            keys.removeAll { $0.key == "⎋" }
            keys.append((key: "⎋", word: "close"))
        }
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

    private static func keys(for focused: ToyApp.Focused?, panes: Panes, enter: String?,
                             message: (views: Bool, replies: Bool), pictures: Int, writes: Bool,
                             reaches: (list: Bool, overview: Bool), isEmpty: Bool, opensInbox: Bool,
                             inbox: [(key: String, word: String)]) -> [(key: String, word: String)] {
        let arrows = (reaches.list ? "←" : "") + (reaches.overview ? "→" : "")
        return switch focused {
        case .channelList?, nil:
            // The list's toggle shows ⌃B, so the keys leave it out. Docked, Esc goes back to writing.
            [("↑↓", "move")] + (writes ? [("→", "messages")] : []) + [("⏎", enter ?? "open")]
                + (opensInbox ? [("␣", "inbox")] : []) + [("/", "filter"), ("⌃N", "new")]
                + (!panes.isChannelListDocked ? [("⎋", "close")] : writes ? [("⎋", "write")] : [])
        case .channelListFilter?: [("↑↓", "move"), ("⏎", "open"), ("⎋", "clear")]
        case .transcript?:
            [("↑↓", "move")] + (arrows.isEmpty ? [] : [(arrows, "panes")]) + [("⏎", "actions")]
                + (message.views ? [("v", "view")] : []) + (message.replies ? [("r", "reply")] : [])
                + [("⌃J", "latest"), ("⎋", "write")]
        case .viewer?: (pictures > 1 ? [("←→", "pictures")] : []) + [("o", "open"), ("⎋", "close")]
        // Enter sends, which everyone knows, so it isn't listed.
        case .composer? where isEmpty:
            // With nothing typed, ↑ browses as Esc does, the arrows go to the panes, and a new line has nothing to
            // follow yet.
            [("↑", "messages")] + (arrows.isEmpty ? [] : [(arrows, "panes")]) + [("⌃K", "commands"), ("⌃G", "editor")]
        case .composer?: [("⇧⏎", "new line"), ("⌃K", "commands"), ("⌃G", "editor"), ("⎋", "browse")]
        // Find's field shows its own keys, and Enter's is the one it has no room for.
        case .find?: [("⏎", "next match")]
        case .reader?: [("↑↓", "scroll"), ("⎋", "back")]
        case .inbox?, .inboxMessages?: inbox
        case .palette?: [("⎋", "close")]
        case .management?: [("⎋", "cancel")]
        case .overview?:
            [("↑↓", "move"), ("←", "messages")] + (enter.map { [("⏎", $0)] } ?? [])
                + (panes.isOverviewDocked ? [("⎋", "back")] : [("⎋", "close")])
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

extension StatusBar {
    /// The Inbox, summing up every channel as the apps' tray does: `? Inbox` in amber while any channel waits on your
    /// reply, `• Inbox` in the unread blue while any holds a message for you, and nothing once you're caught up. Its
    /// mark is bold, and under 100 columns it stands alone, so the keys keep their room. It never counts, since the tray
    /// doesn't. Who's working is presence's to say.
    struct InboxMark: View, Equatable {
        let attention: Channel.Attention?
        var isCompact = false

        init(_ inboxes: [Inbox], isCompact: Bool = false) {
            attention = inboxes.contains { !$0.channel.requests.isEmpty } ? .waiting : inboxes.isEmpty ? nil : .unread
            self.isCompact = isCompact
        }

        /// The columns it takes while it shows.
        var columns: Int { isCompact ? 1 : ColumnWidth.of("? Inbox") }

        @Environment(\.theme) private var theme

        var body: some View {
            if let attention {
                let ink = attention == .waiting ? theme.waiting : theme.unread
                let mark = Glyphs.attention(attention, theme: theme)
                (isCompact ? mark : Text("\(mark) \(Text("Inbox").foregroundStyle(ink))")).lineLimit(1)
            }
        }
    }
}

extension Inboxes {
    /// Every channel with something for you, in the Inbox's order: those waiting on your reply first, then the most
    /// recently active. Archived channels leave it, as they leave the Dock's badge, and so does the open channel unless
    /// it waits on you, since reading its transcript is what clears it.
    static func shown(_ app: ToyApp) -> [Inbox] { shown(app.servers, open: app.openChannel) }

    static func shown(_ servers: ChannelServers, open: ChannelTarget?) -> [Inbox] {
        let listed = Inboxes().listed(in: servers.shown) {
            ChannelListing(catalog: $0, openChannelIDs: $0.openChannelIDs(open))
        }
        return (listed ?? []).filter { $0.target != open || !$0.channel.requests.isEmpty }
    }
}
