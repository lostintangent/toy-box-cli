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
    @Environment(\.size) private var size

    var body: some View {
        let model = app.channelList
        let sections = Self.sections(app.servers, open: app.openChannel, filter: model.filter ?? "",
                                     folded: model.folded, openArchives: model.openArchives)
        let hasFocus = [.channelList, .channelListFilter, .request].contains(app.focus.current)
        let cursor = Self.cursor(model.cursor, in: sections, isFiltering: model.filter != nil)
        let waiting = Self.waiting(app)
        let lines = { (showsPlaceholders: Bool) in
            List(Self.lines(of: sections, open: app.openChannel, cursor: hasFocus ? cursor : nil,
                            answering: model.requests.open, menu: model.menu, showsPlaceholders: showsPlaceholders,
                            width: width, isShort: Panes.isShort(rows: size.rows), theme: theme, now: app.now(),
                            calendar: app.calendar),
                 selection: Binding(get: { cursor }, set: { model.cursor = $0 })) { line in
                if case .channel(let row) = line {
                    request(row.row.target, waiting: waiting,
                            on: menu(on: line.onTapGesture { model.click(line.id, app: app) }, of: row.row.target,
                                     accent: row.accent))
                } else if line.isStop {
                    line.onTapGesture { model.click(line.id, app: app) }
                } else {
                    line.selectionDisabled()
                }
            }
            .scrollPosition(model.scroll)
        }
        let isLoading = capabilities.colorDepth > .ansi && sections.contains(where: \.isLoading)
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(" ")
                HStack(spacing: 0) {
                    Text("  ")
                    if model.filter != nil {
                        TextField("Filter", text: Binding(get: { model.filter ?? "" }, set: { model.filter = $0 }),
                                  prompt: Text("Filter channels").foregroundStyle(theme.secondary))
                            .textFieldStyle(.plain)
                    } else {
                        Text("Toy Box").bold()
                        Spacer(minLength: 1)
                        Text("/ filter").foregroundStyle(theme.secondary, hovered: .default).onTapGesture { model.startFilter(app: app) }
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
                        lines(reduceMotion || context.time >= .milliseconds(300))
                    }
                } else {
                    // The times read again at each minute, and only the rows whose time changed draw again.
                    TimelineView(.everyMinute) { _ in lines(false) }
                }
                Text(" ")
                HStack(spacing: 0) {
                    Text("  + New channel").foregroundStyle(theme.secondary, hovered: .default)
                    Spacer(minLength: 1)
                    Text(Glyphs.key("⌃N", tmux: capabilities.tmux)).bold().foregroundStyle(theme.secondary)
                    Text("  ")
                }
                .onTapGesture { app.management.newChannel(app: app) }
                Text(" ")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider().foregroundStyle(theme.rule)
        }
        // A request answered, here or anywhere else, or replaced, closes once its answer is on its way.
        .onChange(of: model.requests.stands(in: waiting)) { _, stands in if !stands { model.requests.close(app: app) } }
        .frame(width: width)
        .background(theme.panel)
        // The filter and the list share the keyboard, so typing filters and ↑ and ↓ move through what's left.
        .focused(app.focus, equals: model.filter == nil ? .channelList : .channelListFilter)
        .onKeyPress { key in model.press(key, sections: sections, isDrawer: isDrawer, app: app) }
    }

    /// A channel's row, which presents its request beside the list while the pointer rests on it, if it's waiting on
    /// you. Every waiting row shares the one open request, so one shows at a time. Where there are 40 columns or more
    /// beside the list, it sits a column right of the list's edge with its top on the row's first line, up to 50 wide.
    /// Otherwise it sits under the row, a column in from the frame.
    @ViewBuilder private func request(_ target: ChannelTarget, waiting: [ChannelTarget: ChannelWaitingRequest],
                                      on row: some View) -> some View {
        let requests = app.channelList.requests
        let cards = requests.cards
        let beside = size.columns - width - 1
        if let entry = waiting[target] ?? cards.replying.flatMap({ $0.target == target ? $0 : nil }) {
            let isOpen = Binding(get: { requests.open == target },
                                 set: { $0 ? requests.show(target) : requests.close(app: app) })
            if beside >= 40 {
                // The row ends a column short of the list's edge, and the popover a column past it.
                row.popover(isPresented: isOpen, arrowEdge: .trailing, presentsOnHover: true) {
                    RequestPopover(entry: entry, app: app, width: min(50, beside - 1)).padding(.leading, 2)
                }
            } else {
                row.popover(isPresented: isOpen, arrowEdge: .bottom, presentsOnHover: true) {
                    RequestPopover(entry: entry, app: app, width: max(1, size.columns - 2)).padding(.leading, 1)
                }
            }
        } else {
            row
        }
    }

    /// A channel's row, with the Mac's sidebar actions for it in the menu a right-click opens, in its words and order:
    /// Pin or Unpin, Archive or Unarchive, Edit and, set apart, Delete. They have no keys, as the Mac's have none, so a
    /// stray key in the list never starts one.
    private func menu(on row: some View, of target: ChannelTarget, accent: Color) -> some View {
        let model = app.channelList
        let isOpen = Binding(get: { model.menu == target },
                             set: { if $0 { model.menu = target } else if model.menu == target { model.menu = nil } })
        return row.contextMenu(isPresented: isOpen) {
            if let catalog = app.servers.catalogs.first(at: target.serverURL),
               let group = catalog.channels.first(where: { $0.id == target.channelID }).map(\.group) {
                Button(group == .pinned ? "Unpin Channel" : "Pin Channel") {
                    Self.file(target.channelID, in: group == .pinned ? nil : .pinned, of: catalog)
                }
                Button(group == .archived ? "Unarchive Channel" : "Archive Channel") {
                    Self.file(target.channelID, in: group == .archived ? nil : .archived, of: catalog)
                }
                Button("Edit Channel…") { app.management.present(.editChannel(target), app: app) }
                Divider()
                Button("Delete Channel…", role: .destructive) {
                    app.management.present(.deleteChannel(target), app: app)
                }
            }
        }
        // Each server's channels mark the action you're on in its own accent.
        .tint(accent)
    }

    /// Puts a channel in a group, or in none, as pinning and archiving and their undoing do. A channel is in one group
    /// at a time, so pinning an archived one moves it straight to Pinned. It shows at once and is sent once, as the
    /// catalog does it.
    static func file(_ channelID: String, in group: Channel.Group?, of catalog: ChannelCatalogStore) {
        let change: FieldChange<Channel.Group> = group.map { .set($0) } ?? .clear
        Task<Void, Never> { await catalog.edit(EditChannelInput(group: change), for: channelID) }
    }

    /// Every server's waiting requests whose words are known, by channel, which a row can answer from beside the list.
    /// The open channel's is left out, as the Mac leaves out its selection's, since its transcript shows it.
    static func waiting(_ app: ToyApp) -> [ChannelTarget: ChannelWaitingRequest] {
        let entries = app.servers.shown.flatMap { $0.waitingRequests(openChannelIDs: $0.openChannelIDs(app.openChannel)) }
            .filter { $0.request != nil && $0.target != app.openChannel }
        return Dictionary(entries.map { ($0.target, $0) }, uniquingKeysWith: { first, _ in first })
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
    struct Server {
        let catalog: ChannelCatalogStore
        let isFolded: Bool
        /// Whether any of its channels outside Archived waits for you, which a folded section shows.
        let waits: Bool
        /// The groups with channels in them, or nil until the server's channels first load. A folded
        /// section has none.
        let groups: [Group]?

        var id: URL { catalog.api.baseURL }
        var name: String { catalog.name }
        /// Whether its first load is still running.
        var isLoading: Bool { groups == nil && catalog.connection == .connecting }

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
    struct Group {
        enum Kind: String {
            case pinned = "Pinned", recent = "Recent", archived = "Archived"
        }

        let kind: Kind
        let count: Int
        let rows: [Row]

        var isOpen: Bool { rows.count == count }

        init(kind: Kind, count: Int?, rows: [Row]) {
            self.kind = kind
            self.count = count ?? rows.count
            self.rows = rows
        }
    }

    /// A channel as the list shows it: the channel, what needs you there and who's working in it.
    struct Row: Equatable {
        let target: ChannelTarget
        /// The channel as its own stream has it while it's open, and as the list has it otherwise.
        let channel: Channel
        let attention: Channel.Attention?
        /// Lead first. None while the server's presence is unavailable.
        let working: [ChannelAgent]
        /// The channel's uploaded image, when its avatar is one.
        let picture: Tile.Picture?

        var updatedAt: Date? { try? Date(channel.updatedAt, strategy: .iso8601) }

        /// Its folder's name, which its row shows in place of its purpose, as the Mac's sidebar and the web do. The
        /// server's home isn't this Mac's, so the folder is never shortened to `~`.
        var folder: String? {
            guard let directory = channel.directory, !directory.isEmpty else { return nil }
            return Channel.folderName(of: directory)
        }

        /// Its folder's name, marked as `ls -F` marks a folder, or else the first line of its purpose, in words.
        var detail: String? { folder.map { $0 + "/" } ?? channel.purposePreview }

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
