import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The channel list: a section for each server, with its pinned and recent channels and a closed
/// Archived, each row with what needs you and who's working, as the Apple apps' sidebar lists them, and
/// `+ New channel` at its foot.
/// It reads the servers' stores as it draws, so it holds nothing of theirs.
struct ChannelList: View {
    let app: ToyApp
    /// The list's width, whose last column is its edge's rule.
    let width: Int
    /// Whether it slides over the transcript, which Esc closes, rather than docking beside it.
    let isDrawer: Bool

    @Environment(\.theme) private var theme
    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.capabilities) private var capabilities

    var body: some View {
        let model = app.channelList
        let sections = Self.sections(app.servers, open: app.openChannel, filter: model.filter ?? "",
                                     folded: model.folded, openArchives: model.openArchives)
        let hasFocus = [.channelList, .channelListFilter].contains(app.focus.current)
        let lines = { (showsPlaceholders: Bool) in
            Self.lines(of: sections, open: app.openChannel, cursor: hasFocus ? model.cursor : nil,
                       isFiltering: model.filter != nil, showsPlaceholders: showsPlaceholders, theme: theme, now: app.now(),
                       calendar: app.calendar)
        }
        let isLoading = capabilities.colorDepth > .ansi && sections.contains { $0.groups == nil && $0.catalog.connection == .connecting }
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(" ")
                HStack(spacing: 0) {
                    Text("  ")
                    if model.filter != nil {
                        TextEditor(text: Binding(get: { model.filter ?? "" }, set: { model.filter = $0 }),
                                   prompt: Text("Filter channels").foregroundStyle(theme.secondary))
                            .focused(app.focus, equals: .channelListFilter)
                    } else {
                        Text("Channels").bold()
                        Spacer(minLength: 1)
                        Text("/ filter").foregroundStyle(theme.secondary)
                    }
                    Text("  ")
                }
                Text(" ")
                if let empty = Self.emptyState(sections, isFiltering: model.filter != nil) {
                    Text("  \(empty)").foregroundStyle(theme.secondary)
                }
                if isLoading {
                    // A first load shows nothing for 300 ms, then its placeholders.
                    TimelineView(.periodic(by: .milliseconds(300))) { context in
                        List(lines(reduceMotion || context.time >= .milliseconds(300))) { $0 }.scrollPosition(model.scroll)
                    }
                } else {
                    // The times read again at each minute, and only the rows whose time changed draw again.
                    TimelineView(.everyMinute) { _ in
                        List(lines(false)) { $0 }.scrollPosition(model.scroll)
                    }
                }
                Text(" ")
                HStack(spacing: 0) {
                    Text("  + New channel").foregroundStyle(theme.secondary)
                    Spacer(minLength: 1)
                    Text("⌃N").bold().foregroundStyle(theme.secondary)
                    Text("  ")
                }
                .onTapGesture { app.management.newChannel(app: app) }
                Text(" ")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider().foregroundStyle(theme.rule)
        }
        .frame(width: width)
        .background(theme.panel)
        .focused(app.focus, equals: .channelList)
        .onKeyPress { key in model.press(key, lines: lines(false), isDrawer: isDrawer, app: app) }
    }

    /// What the list says when it has no channels to show: that none match the filter, or, once every server has
    /// answered with none, what channels are for.
    static func emptyState(_ sections: [Server], isFiltering: Bool) -> String? {
        guard sections.allSatisfy({ $0.groups?.isEmpty == true && !$0.isFolded }) else { return nil }
        return isFiltering ? "No channels match your filter" : "Channels keep a team of agents working together."
    }

    /// Each server's section, in the list's order: the server `toy` connected through, then its peers.
    /// `open` is the channel on screen, whose row shows only that it's waiting. A filter keeps the
    /// channels whose name, purpose or folder matches, and opens Archived while it does.
    static func sections(_ servers: ChannelServers, open: ChannelTarget?, filter: String = "", folded: Set<URL> = [],
                         openArchives: Set<URL> = []) -> [Server] {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return servers.shown.map { catalog in
            Server(catalog, open: open, query: query, isFolded: folded.contains(catalog.api.baseURL),
                   showsArchived: !query.isEmpty || openArchives.contains(catalog.api.baseURL))
        }
    }
}

extension ChannelList {
    /// A server's section, which every server has, even a lone one, so a peer that joins never reshapes
    /// the list: its name and connection, then its groups once its channels load, unless it's folded.
    struct Server: Identifiable {
        let catalog: ChannelCatalogStore
        let isFolded: Bool
        /// Whether any of its channels outside Archived waits for you, which a folded section shows.
        let waits: Bool
        /// The groups with channels in them, or nil until the server's channels first load. A folded
        /// section has none.
        let groups: [Group]?

        var id: URL { catalog.api.baseURL }
        var name: String { catalog.name }

        init(_ catalog: ChannelCatalogStore, open: ChannelTarget?, query: String, isFolded: Bool, showsArchived: Bool) {
            self.catalog = catalog
            self.isFolded = isFolded
            let openChannelIDs = catalog.openChannelIDs(open)
            waits = catalog.waitingRequests(openChannelIDs: openChannelIDs).contains { $0.channel.group != .archived }
            guard catalog.isLoaded else {
                groups = nil
                return
            }
            guard !isFolded else {
                groups = []
                return
            }
            let listing = ChannelListing(catalog: catalog, openChannelIDs: openChannelIDs)
            let channels = catalog.channels.filter { $0.matches(query) }
            func rows(_ group: Channel.Group?) -> [Row] {
                channels.filter { $0.group == group }.compactMap { Row($0, in: catalog, listing: listing) }
            }
            let archived = rows(.archived)
            groups = [
                Group(kind: .pinned, count: nil, rows: rows(.pinned)),
                Group(kind: .recent, count: nil, rows: rows(nil)),
                Group(kind: .archived, count: archived.count, rows: showsArchived ? archived : []),
            ].filter { $0.count > 0 }
        }
    }

    /// Pinned, Recent or Archived, in that order. Archived stays closed, counting its channels, until
    /// it's opened.
    struct Group: Identifiable {
        enum Kind {
            case pinned, recent, archived

            var title: String {
                switch self {
                case .pinned: "Pinned"
                case .recent: "Recent"
                case .archived: "Archived"
                }
            }
        }

        let kind: Kind
        let count: Int
        let rows: [Row]

        var id: Kind { kind }
        var isOpen: Bool { rows.count == count }

        init(kind: Kind, count: Int?, rows: [Row]) {
            self.kind = kind
            self.count = count ?? rows.count
            self.rows = rows
        }
    }

    /// A channel as the list shows it: the channel, what needs you there and who's working in it.
    struct Row: Identifiable, Equatable {
        let target: ChannelTarget
        /// The channel as its own stream has it while it's open, and as the list has it otherwise.
        let channel: Channel
        let attention: Channel.Attention?
        /// Lead first. None while the server's presence is unavailable.
        let working: [ChannelAgent]
        /// The channel's uploaded image, when its avatar is one.
        let picture: Tile.Picture?

        var id: ChannelTarget { target }
        var updatedAt: Date? { try? Date(channel.updatedAt, strategy: .iso8601) }

        /// The first line of its purpose, or else its folder's name, marked as `ls -F` marks a folder. The server's
        /// home isn't this Mac's, so the folder is never shortened to `~`.
        var detail: String? {
            if let purpose = channel.purposePreview { return purpose }
            guard let directory = channel.directory, !directory.isEmpty else { return nil }
            return Channel.folderName(of: directory) + "/"
        }

        init?(_ listed: Channel, in catalog: ChannelCatalogStore, listing: ChannelListing) {
            guard let target = catalog.target(listed.id) else { return nil }
            self.target = target
            channel = listing.channel(listed)
            attention = listing.attention(listed)
            working = catalog.working.isEmpty ? [] : listing.working(listed, agents: listing.agents(listed))
            picture = Tile.Picture(channel, api: catalog.api)
        }
    }
}

extension ChannelCatalogStore {
    /// The open channel's ID when it's on this server, which is all the Apple apps' listing needs of it.
    func openChannelIDs(_ open: ChannelTarget?) -> Set<String> {
        guard let open, open.serverURL == ChannelTarget.normalizedServer(api.baseURL) else { return [] }
        return [open.channelID]
    }
}
