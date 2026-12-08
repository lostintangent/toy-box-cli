import Foundation
import ToyBoxClient
import ToyBoxKit

/// The channel list: each server's channels, pinned, recent and archived, each with what needs you
/// and who's working there, as the Apple apps' sidebar lists them. It's read from the stores on each
/// frame, so it holds nothing of its own.
struct ChannelList {
    var servers: [Server]

    /// `open` is the channel on screen, whose row shows only that it's waiting. A filter keeps the
    /// channels whose name, purpose or folder matches, and opens Archived while it does. `folded` and
    /// `openArchives` are the servers whose sections are folded and whose Archived is open.
    init(_ servers: ChannelServers, open: ChannelTarget?, filter: String = "", folded: Set<URL> = [],
         openArchives: Set<URL> = []) {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        self.servers = servers.shown.map { catalog in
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
        var connection: Connection { Connection(catalog) }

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

    /// A channel's row: its mark, name and time, its folder or purpose, who's working in it and its
    /// attention.
    struct Row: Identifiable {
        let target: ChannelTarget
        /// The channel as its own stream has it while it's open, and as the list has it otherwise.
        let channel: Channel
        let attention: Channel.Attention?
        let working: [ChannelAgent]

        var id: ChannelTarget { target }
        var updatedAt: Date? { try? Date(channel.updatedAt, strategy: .iso8601) }

        /// The folder's name when the channel has one, otherwise the first line of its purpose.
        var detail: Detail? {
            if let directory = channel.directory, !directory.isEmpty { return .folder(Channel.folderName(of: directory)) }
            return channel.purposePreview.map(Detail.purpose)
        }

        init?(_ listed: Channel, in catalog: ChannelCatalogStore, listing: ChannelListing) {
            guard let target = catalog.target(listed.id) else { return nil }
            self.target = target
            channel = listing.channel(listed)
            attention = listing.attention(listed)
            working = catalog.working.isEmpty ? [] : listing.working(listed, agents: listing.agents(listed))
        }
    }

    enum Detail: Equatable {
        case folder(String)
        case purpose(String)
    }
}

extension ChannelCatalogStore {
    /// The open channel's ID when it's on this server, which is all the Apple apps' listing needs of it.
    func openChannelIDs(_ open: ChannelTarget?) -> Set<String> {
        guard let open, open.serverURL == ChannelTarget.normalizedServer(api.baseURL) else { return [] }
        return [open.channelID]
    }
}
