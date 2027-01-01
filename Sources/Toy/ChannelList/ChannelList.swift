import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The channel list: a section for each server, with its pinned and recent channels and a closed
/// Archived, each row with its one mark for what's there for you and who's working, as the Apple apps' sidebar lists
/// them, and `+ New channel` at its foot. Each row opens its channel's inbox beside it.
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
        let hasFocus = [.channelList, .channelListFilter, .inbox, .inboxMessages].contains(app.focus.current)
        let cursor = Self.cursor(model.cursor, in: sections, isFiltering: model.filter != nil)
        let lines = { (showsPlaceholders: Bool) in
            List(Self.lines(of: sections, open: app.openChannel, cursor: hasFocus ? cursor : nil,
                            inbox: model.inbox.open, menu: model.menu, checks: model.inbox.checks,
                            showsPlaceholders: showsPlaceholders, width: width, isShort: Panes.isShort(rows: size.rows),
                            theme: theme, now: app.now(), calendar: app.calendar),
                 selection: Binding(get: { cursor }, set: { model.cursor = $0 })) { line in
                if case .channel(let row) = line {
                    inbox(row.row.target,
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
        // An inbox that closed as its reply sent gives the keyboard back, and the open channel's opens nothing.
        .onChange(of: model.inbox.open) { _, open in if open == nil { model.inbox.closed(app: app) } }
        .onChange(of: app.openChannel) { _, open in if open != nil, model.inbox.open == open { model.inbox.close(app: app) } }
        .frame(width: width)
        .background(theme.panel)
        // The filter and the list share the keyboard, so typing filters and ↑ and ↓ move through what's left.
        .focused(app.focus, equals: model.filter == nil ? .channelList : .channelListFilter)
        .onKeyPress { key in model.press(key, sections: sections, isDrawer: isDrawer, app: app) }
    }

    /// A channel's row, which presents its inbox beside the list while the pointer rests on it, unless it's the open
    /// channel, whose transcript already shows it all. Every row shares the one open inbox, so one shows at a time.
    /// Where there are 40 columns or more beside the list, it sits a column right of the list's edge with its top on the
    /// row's first line, up to 50 wide. Otherwise it sits under the row, a column in from the frame.
    @ViewBuilder private func inbox(_ target: ChannelTarget, on row: some View) -> some View {
        let inbox = app.channelList.inbox
        let beside = size.columns - width - 1
        if target != app.openChannel {
            let isOpen = Binding(get: { inbox.open == target },
                                 set: { $0 ? inbox.show(target) : inbox.open == target ? inbox.close(app: app) : () })
            if beside >= 40 {
                // The row ends a column short of the list's edge, and the inbox a column past it.
                row.popover(isPresented: isOpen, arrowEdge: .trailing, presentsOnHover: true) {
                    ChannelInbox(target: target, app: app, width: min(50, beside - 1)).padding(.leading, 2)
                }
            } else {
                row.popover(isPresented: isOpen, arrowEdge: .bottom, presentsOnHover: true) {
                    ChannelInbox(target: target, app: app, width: max(1, size.columns - 2)).padding(.leading, 1)
                }
            }
        } else {
            row
        }
    }

    /// A channel's row, with the Mac's sidebar actions for it in the menu a right-click opens, in its words and order:
    /// Mark as Read, set apart, while it has something to clear, then Pin or Unpin, Archive or Unarchive, Edit and, set
    /// apart, Delete. They have no keys, as the Mac's have none, so a stray key in the list never starts one.
    private func menu(on row: some View, of target: ChannelTarget, accent: Color) -> some View {
        let model = app.channelList
        let isOpen = Binding(get: { model.menu == target },
                             set: { if $0 { model.menu = target } else if model.menu == target { model.menu = nil } })
        return row.contextMenu(isPresented: isOpen) {
            if let catalog = app.servers.catalogs.first(at: target.serverURL),
               let listed = catalog.channels.first(where: { $0.id == target.channelID }) {
                let group = listed.group
                if ChannelListing(catalog: catalog, openChannelIDs: catalog.openChannelIDs(app.openChannel))
                    .channel(listed).canMarkRead {
                    Button("Mark as Read") { Task<Void, Never> { await catalog.markRead(target.channelID) } }
                    Divider()
                }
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
        /// What a folded section marks for the rows it hides: waiting while any of them waits on you, otherwise
        /// unread while one other than the open channel holds a message for you. Archived channels mark neither.
        let mark: Channel.Attention?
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
            let listing = ChannelListing(catalog: catalog, openChannelIDs: openChannelIDs)
            mark = listing.collapsedAttention
            guard catalog.isLoaded else {
                groups = nil
                return
            }
            guard !isFolded else {
                groups = []
                return
            }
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

    /// A channel as the list shows it: the channel, its mark and who's working in it.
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
