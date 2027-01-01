import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

extension ChannelList {
    /// One line of the list, or two for a channel: a server's heading, a channel, Archived, the gap between servers,
    /// or the space after a channel. Each is a value, so a line whose value hasn't changed doesn't draw again.
    enum Line: View, Identifiable, Equatable {
        case server(ServerHeading)
        case channel(ChannelRow)
        case archived(ArchivedHeading)
        case placeholder(Placeholder)
        case gap(URL)
        case space(ID)

        indirect enum ID: Hashable {
            case server(URL)
            case channel(ChannelTarget)
            case archived(URL)
            case placeholder(URL, Int)
            case gap(URL)
            /// The blank row after a channel or a placeholder.
            case space(ID)
        }

        var id: ID {
            switch self {
            case .server(let heading): .server(heading.server)
            case .channel(let row): .channel(row.row.target)
            case .archived(let heading): .archived(heading.server)
            case .placeholder(let placeholder): .placeholder(placeholder.server, placeholder.index)
            case .gap(let server): .gap(server)
            case .space(let after): .space(after)
            }
        }

        /// Whether the cursor can rest on it: a server's heading, a channel or Archived.
        var isStop: Bool {
            switch self {
            case .server, .channel, .archived: true
            case .placeholder, .gap, .space: false
            }
        }

        var body: some View {
            switch self {
            case .server(let heading): heading
            case .channel(let row): row
            case .archived(let heading): heading
            case .placeholder(let placeholder): placeholder
            case .gap, .space: Text(" ")
            }
        }
    }

    /// Where the cursor stands: where it was, unless a filter narrows the list past it, which moves it to the first
    /// channel that shows, or its channel is folded away, which puts it on the server's heading or the Archived row
    /// that holds it, so the cursor always shows.
    static func cursor(_ cursor: Line.ID?, in sections: [Server], isFiltering: Bool) -> Line.ID? {
        let shown = sections.flatMap { $0.groups ?? [] }.flatMap(\.rows)
        guard cursor != nil, !shown.contains(where: { cursor == .channel($0.target) }) else { return cursor }
        if isFiltering { return shown.first.map { .channel($0.target) } }
        guard case .channel(let target)? = cursor,
              let server = sections.first(where: { $0.catalog.target(target.channelID) == target }),
              let channel = server.catalog.channels.first(where: { $0.id == target.channelID }) else { return cursor }
        if server.isFolded { return .server(server.id) }
        return channel.group == .archived ? .archived(server.id) : cursor
    }

    /// The lines of every section in a list `width` columns wide, with the open channel and the cursor marked, and a
    /// blank row after each channel unless `isShort` says every row counts. A server whose first load is running shows
    /// placeholder rows once `showsPlaceholders` says it's run long enough. A row whose reply just sent wears the
    /// check `checks` holds for it.
    static func lines(of sections: [Server], open: ChannelTarget?, cursor: Line.ID?, inbox: ChannelTarget? = nil,
                      menu: ChannelTarget? = nil, checks: CardChecks? = nil, showsPlaceholders: Bool = false,
                      width: Int, isShort: Bool = false, theme: Theme, now: Date, calendar: Calendar) -> [Line] {
        var lines: [Line] = []
        func spaced(_ line: Line) {
            lines.append(line)
            if !isShort { lines.append(.space(line.id)) }
        }
        for server in sections {
            // One blank row separates servers, the space after a channel included.
            if !lines.isEmpty, case .space? = lines.last {} else if !lines.isEmpty { lines.append(.gap(server.id)) }
            let accent = theme.accent(server.catalog.accentColor)
            lines.append(.server(ServerHeading(server: server.id, name: server.name, connection: server.catalog.connection,
                                               isFolded: server.isFolded, mark: server.isFolded ? server.mark : nil,
                                               isLoadingLong: showsPlaceholders && server.isLoading,
                                               hasCursor: cursor == .server(server.id), accent: accent, theme: theme)))
            if server.isLoading, showsPlaceholders {
                for index in 0..<3 { spaced(.placeholder(Placeholder(server: server.id, index: index, theme: theme))) }
            }
            // Pinned channels come first, each with its pin, then the rest, with no heading over either.
            for group in server.groups ?? [] {
                if group.kind == .archived {
                    lines.append(.archived(ArchivedHeading(server: server.id, count: group.count, isOpen: group.isOpen,
                                                           hasCursor: cursor == .archived(server.id), accent: accent,
                                                           theme: theme)))
                }
                for row in group.rows {
                    let time = row.updatedAt.map { ChannelActivityTime.label(for: $0, now: now, calendar: calendar) } ?? ""
                    spaced(.channel(ChannelRow(row: row, time: time, isPinned: group.kind == .pinned,
                                               isOpen: row.target == open,
                                               isLit: [inbox, menu].contains(row.target),
                                               isSent: checks?[row.target] == .sent,
                                               hasCursor: cursor == .channel(row.target), width: width, accent: accent,
                                               theme: theme)))
                }
            }
        }
        return lines
    }

    /// A channel's two lines. The first has its tile, its name, bold while it waits on you or is unread, and
    /// its time, with a pin before it while it's pinned. The second has its folder or purpose, the stack of who's
    /// working with how many more, and its one mark. The open channel wears the selection's fill, and the cursor the
    /// accent's bar.
    struct ChannelRow: View, Equatable {
        let row: Row
        let time: String
        let isPinned: Bool
        let isOpen: Bool
        /// Whether its inbox is open beside the list, or its menu, which keeps it lit as the pointer lit it.
        var isLit = false
        /// Whether its reply just sent from its inbox, so it wears the check in the finished green until it settles.
        var isSent = false
        let hasCursor: Bool
        /// The list's width, edge included, which decides how many faces the stack shows.
        let width: Int
        let accent: Color
        let theme: Theme

        /// How many faces the stack shows: as many as it may while the folder or purpose keeps 10 columns, giving them
        /// up one at a time as the Apple apps' `AgentAvatarStack.faceLimits` allows.
        private var faces: Int {
            let count = row.working.count
            let limits = Stack.faceLimits(for: count)
            // The second line runs from column 6 to the edge: the folder or purpose, a column, the stack and how many
            // more, a column, the attention and a column.
            func room(_ faces: Int) -> Int {
                let more = count > faces ? 2 + String(count - faces).count : 0
                return width - 7 - 1 - (2 * faces + 1) - more - 3
            }
            return limits.first { room($0) >= 10 } ?? limits.last ?? 0
        }

        var body: some View {
            // The open channel fills itself, and any other sits on the pane, so the pointer's fill shows under it.
            if isOpen { lines.background(theme.selection) } else if isLit { lines.background(theme.lit(theme.panel)) }
            else { lines }
        }

        private var lines: some View {
            let bar = Text(hasCursor ? Glyphs.cursor : " ").foregroundStyle(accent)
            // The channel's avatar heads both lines, its name's and its detail's.
            return HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    Text("\(bar) ")
                    Text("\(bar) ")
                }
                Tile(row.channel, picture: row.picture, rows: 2)
                Text(" ")
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text(row.channel.name).bold([.waiting, .unread].contains(row.attention)).lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 1)
                        HStack(spacing: 0) {
                            if isPinned {
                                Symbol(name: .pin, ink: theme.secondary, fallback: Glyphs.pin)
                                Text(" ")
                            }
                            Text(time).foregroundStyle(theme.secondary).lineLimit(1)
                        }
                        .layoutPriority(1)
                        Text(" ")
                    }
                    HStack(spacing: 0) {
                        if let folder = row.folder {
                            Folder(name: folder, ink: theme.secondary)
                        } else {
                            Text(row.channel.purposePreview ?? "").foregroundStyle(theme.secondary).lineLimit(1)
                                .truncationMode(.tail)
                        }
                        Spacer(minLength: 1)
                        if faces > 0 {
                            HStack(spacing: 0) {
                                Stack(row.working.prefix(faces).map { Tile($0, theme: theme) })
                                if row.working.count > faces {
                                    Text(" +\(row.working.count - faces)").foregroundStyle(theme.secondary)
                                }
                            }
                            .layoutPriority(1)
                        }
                        Text(" ")
                        (isSent ? Glyphs.attention(.finished, theme: theme) : row.attention.map { Glyphs.attention($0, theme: theme) })
                            ?? Text(" ")
                        Text(" ")
                    }
                }
            }
        }
    }

    /// A server's heading: its name in bold secondary ink, led by `!` while it can't connect, or a spinner while
    /// it reconnects or its first load has run long, saying so after its name. It ends with its mark in the attention
    /// column, `▾` while it's open and `▸` while it's folded, and a folded one marks what its rows would two columns
    /// before it, `?` or `•`, so the fold's mark never moves.
    struct ServerHeading: View, Equatable {
        let server: URL
        let name: String
        let connection: ChannelCatalogStore.Connection
        let isFolded: Bool
        /// What its folded rows mark.
        let mark: Channel.Attention?
        let isLoadingLong: Bool
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            HStack(spacing: 0) {
                Text("\(Text(hasCursor ? Glyphs.cursor : " ").foregroundStyle(accent)) ")
                switch connection {
                case .cannotConnect: Text("\(Text("!").bold().foregroundStyle(theme.error)) ")
                case .reconnecting: HStack(spacing: 0) { ProgressView().foregroundStyle(theme.secondary); Text(" ") }
                case .connecting where isLoadingLong:
                    HStack(spacing: 0) { ProgressView().foregroundStyle(theme.secondary); Text(" ") }
                case .connecting, .connected: EmptyView()
                }
                Text(name).bold().foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                switch connection {
                case .cannotConnect: Text(" Can't connect").foregroundStyle(theme.secondary).lineLimit(1)
                case .reconnecting: Text(" Reconnecting…").foregroundStyle(theme.secondary).lineLimit(1)
                case .connecting, .connected: EmptyView()
                }
                Spacer(minLength: 1)
                if let mark { Text("\(Glyphs.attention(mark, theme: theme)) ") }
                Text("\(Text(isFolded ? "▸" : "▾").foregroundStyle(theme.secondary)) ")
            }
        }
    }

    /// Where a channel will be while a server's first load runs: a blank tile, and thin bars where the name, the
    /// time and the purpose go, in upper half blocks of the selection's color. Each is a little different.
    struct Placeholder: View, Equatable {
        let server: URL
        let index: Int
        let theme: Theme

        var body: some View {
            let bar = { (length: Int) in Text(String(repeating: "▀", count: length)).foregroundStyle(theme.selection) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("  \(Text("▐█▌").foregroundStyle(theme.selection)) \(bar(12 - index * 2))")
                    Spacer(minLength: 1)
                    Text("\(bar(4)) ")
                }
                Text("      \(bar(8 + index * 2))")
            }
        }
    }

    /// Archived and how many channels it holds, in the secondary ink, with the server's mark at its end: `▸` while
    /// it's closed and `▾` while it's open over them.
    struct ArchivedHeading: View, Equatable {
        let server: URL
        let count: Int
        let isOpen: Bool
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            HStack(spacing: 0) {
                Text("\(Text(hasCursor ? Glyphs.cursor : " ").foregroundStyle(accent)) \(Text("Archived \(count)").foregroundStyle(theme.secondary))")
                    .lineLimit(1)
                Spacer(minLength: 1)
                Text("\(Text(isOpen ? "▾" : "▸").foregroundStyle(theme.secondary)) ")
            }
        }
    }
}
