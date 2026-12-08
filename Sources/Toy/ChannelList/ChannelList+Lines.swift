import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

extension ChannelList {
    /// One line of the list, or two for a channel: a server's heading, a group's, a channel, Archived, or the gap
    /// between servers. Each is a value, so a line whose value hasn't changed doesn't draw again.
    enum Line: View, Identifiable, Equatable {
        case server(ServerHeading)
        case group(GroupHeading)
        case channel(ChannelRow)
        case archived(ArchivedHeading)
        case gap(URL)

        enum ID: Hashable {
            case server(URL)
            case group(URL, Group.Kind)
            case channel(ChannelTarget)
            case archived(URL)
            case gap(URL)
        }

        var id: ID {
            switch self {
            case .server(let heading): .server(heading.server)
            case .group(let heading): .group(heading.server, heading.kind)
            case .channel(let row): .channel(row.row.target)
            case .archived(let heading): .archived(heading.server)
            case .gap(let server): .gap(server)
            }
        }

        /// Whether the list's cursor is on it.
        var hasCursor: Bool {
            switch self {
            case .server(let heading): heading.hasCursor
            case .channel(let row): row.hasCursor
            case .archived(let heading): heading.hasCursor
            case .group, .gap: false
            }
        }

        /// Whether the list's cursor can rest on it: a server's heading, a channel or Archived.
        var holdsCursor: Bool {
            switch self {
            case .server, .channel, .archived: true
            case .group, .gap: false
            }
        }

        var body: some View {
            switch self {
            case .server(let heading): heading
            case .group(let heading): heading
            case .channel(let row): row
            case .archived(let heading): heading
            case .gap: Text(" ")
            }
        }
    }

    /// The lines of every section, with the open channel and the cursor marked. While a filter narrows the list,
    /// a cursor on a channel that no longer shows moves to the first one that does.
    static func lines(of sections: [Server], open: ChannelTarget?, cursor: Line.ID?, isFiltering: Bool = false,
                      theme: Theme, now: Date) -> [Line] {
        var cursor = cursor
        if isFiltering, cursor != nil, case let shown = sections.flatMap({ $0.groups ?? [] }).flatMap(\.rows),
           !shown.contains(where: { cursor == .channel($0.target) }) {
            cursor = shown.first.map { .channel($0.target) }
        }
        var lines: [Line] = []
        for server in sections {
            if !lines.isEmpty { lines.append(.gap(server.id)) }
            let accent = theme.accent(server.catalog.accentColor)
            lines.append(.server(ServerHeading(server: server.id, name: server.name, connection: server.catalog.connection,
                                               waits: server.isFolded && server.waits,
                                               hasCursor: cursor == .server(server.id), accent: accent, theme: theme)))
            let groups = server.groups ?? []
            // Pinned and Recent are headed only when a server has both.
            let headsGroups = groups.count { $0.kind != .archived } > 1
            for group in groups {
                if group.kind == .archived {
                    lines.append(.archived(ArchivedHeading(server: server.id, count: group.count, isOpen: group.isOpen,
                                                           hasCursor: cursor == .archived(server.id), accent: accent,
                                                           theme: theme)))
                } else if headsGroups {
                    lines.append(.group(GroupHeading(server: server.id, kind: group.kind, theme: theme)))
                }
                for row in group.rows {
                    let time = row.updatedAt.map { ChannelActivityTime.label(for: $0, now: now) } ?? ""
                    lines.append(.channel(ChannelRow(row: row, time: time, isOpen: row.target == open,
                                                     hasCursor: cursor == .channel(row.target), accent: accent,
                                                     theme: theme)))
                }
            }
        }
        return lines
    }

    /// A channel's two lines. The first has its tile, its name, bold while it waits on you or is unread, and
    /// its time. The second has its folder or purpose, a spinner for each of up to three working agents, and
    /// its attention. The open channel wears the selection's fill, and the cursor the accent's bar.
    struct ChannelRow: View, Equatable {
        let row: Row
        let time: String
        let isOpen: Bool
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            let bar = Text(hasCursor ? Glyphs.cursor : " ").foregroundStyle(accent)
            let surface = isOpen ? theme.selection : theme.panel
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("\(bar) ")
                    Tile(row.channel)
                    Text(" ")
                    Text(row.channel.name).bold([.waiting, .unread].contains(row.attention)).lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 1)
                    Text(time).foregroundStyle(theme.secondary).lineLimit(1).layoutPriority(1)
                    Text(" ")
                }
                HStack(spacing: 0) {
                    Text("\(bar)     ")
                    Text(row.detail ?? "").foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 1)
                    HStack(spacing: 0) {
                        ForEach(row.working.prefix(3)) { agent in
                            ProgressView().foregroundStyle(theme.mark(agent.avatar?.color ?? Tile.channelFill, on: surface))
                        }
                    }
                    .layoutPriority(1)
                    Text(" ")
                    row.attention.map { Glyphs.attention($0, theme: theme) } ?? Text(" ")
                    Text(" ")
                }
            }
            .background(surface)
        }
    }

    /// A server's heading: its name in bold secondary ink, led by `!` while it can't connect or a spinner
    /// while it reconnects, saying so after its name. A folded section ends with `?` while one of its
    /// channels waits on you.
    struct ServerHeading: View, Equatable {
        let server: URL
        let name: String
        let connection: ChannelCatalogStore.Connection
        let waits: Bool
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            HStack(spacing: 0) {
                Text("\(Text(hasCursor ? Glyphs.cursor : " ").foregroundStyle(accent)) ")
                switch connection {
                case .cannotConnect: Text("\(Text("!").bold().foregroundStyle(theme.error)) ")
                case .reconnecting: HStack(spacing: 0) { ProgressView().foregroundStyle(theme.secondary); Text(" ") }
                case .connecting, .connected: EmptyView()
                }
                Text(name).bold().foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                switch connection {
                case .cannotConnect: Text(" Can't connect").foregroundStyle(theme.secondary).lineLimit(1)
                case .reconnecting: Text(" Reconnecting…").foregroundStyle(theme.secondary).lineLimit(1)
                case .connecting, .connected: EmptyView()
                }
                Spacer(minLength: 1)
                waits ? Glyphs.attention(.waiting, theme: theme) : Text(" ")
                Text(" ")
            }
        }
    }

    /// Pinned or Recent, in the secondary ink.
    struct GroupHeading: View, Equatable {
        let server: URL
        let kind: Group.Kind
        let theme: Theme

        var body: some View {
            Text("  \(kind.title)").foregroundStyle(theme.secondary)
        }
    }

    /// Archived, closed with `▸` and how many channels it holds, or open over them.
    struct ArchivedHeading: View, Equatable {
        let server: URL
        let count: Int
        let isOpen: Bool
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            let bar = Text(hasCursor ? Glyphs.cursor : " ").foregroundStyle(accent)
            Text("\(bar) \(Text(isOpen ? "Archived" : "▸ Archived \(count)").foregroundStyle(theme.secondary))")
        }
    }
}
