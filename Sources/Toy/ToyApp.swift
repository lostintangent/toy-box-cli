import Foundation
import ImageIO
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The app: its servers, the open channel, what has focus, and the frame loop.
@Observable
public final class ToyApp: App {
    /// The version in the Info.plist the `toy` binary carries.
    public nonisolated static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    /// Every server opened this run: the one `toy` connected through, then the peers it lists.
    let servers: ChannelServers
    /// Every message sent until its server confirms it. Each server's catalog delivers its own.
    let outbox: ChannelOutbox
    /// The channel on screen.
    private(set) var openChannel: ChannelTarget?
    /// Its transcript.
    private(set) var transcript: ChannelTranscript.Model?
    /// Its composer.
    private(set) var composer: Composer.Model?
    /// What has the keyboard.
    let focus = Focus<Focused>(.channelList)
    let channelList = ChannelList.Model()
    let overview = Overview.Model()
    let reader: Reader.Model
    let palette = Palette.Model()
    let management = Management.Model()
    let viewer = Viewer.Model()
    /// The code blocks Copy Code copied, whose headers say so for a moment.
    let copiedCode: CopiedCode
    /// Check for Updates… and the restart into what it installed.
    let update: Update
    /// What each server last held, for the notifications.
    @ObservationIgnored let notifications = Notifications()
    @ObservationIgnored let connections: ChannelConnections
    /// The time that times on screen are told from, which tests set.
    @ObservationIgnored let now: () -> Date
    /// The days, time zone and locale that times on screen are written in, which tests pin.
    @ObservationIgnored let calendar: Calendar
    /// A launch address that isn't the saved server's, which `connect()` checks before it opens.
    @ObservationIgnored private var unchecked: String?

    /// The one session `toy` asks its servers through, streams included, which keeps nothing on disk: no HTTP cache,
    /// cookies or CFNetwork's stores. Those would write into the person's caches, and a toy just restarted into a new
    /// version waits a second each time it opens one. Streams stay open, so it allows as many connections to a server
    /// as ToyBoxClient's own session for streams does, and a stream never holds up a request.
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpMaximumConnectionsPerHost = 64
        return URLSession(configuration: configuration)
    }()

    /// `toy` reopens the server it saved, and `toy <address>` checks another once before it opens and
    /// saves it, in `connect()`. Without `saves`, the address opens at once for this run alone and
    /// nothing is saved. An address that can't be a server throws, in the Apple apps' words for what
    /// to fix. `toy` saves to its standard defaults, which its Info.plist's identifier keeps apart from
    /// the Mac app's. With `connectsAfterFirstFrame`, its servers stream once the first frame is out, when `body`'s
    /// task makes them active, so the network takes nothing from that frame.
    init(address: String?, defaults: UserDefaults, saves: Bool, outbox: ChannelOutbox,
         session: URLSession = ToyApp.session, now: @escaping () -> Date = { .now },
         calendar: Calendar = .autoupdatingCurrent, drafts draftsFolder: URL? = nil,
         connectsAfterFirstFrame: Bool = false) throws {
        if let address { _ = try ChannelAPI(serverURL: address, session: session) }
        let saved = ChannelServers.saved(in: defaults)
        let checks = saves && address != nil
            && address.flatMap { ChannelTarget.normalizedServer($0) } != saved.flatMap { ChannelTarget.normalizedServer($0) }
        let connections = ChannelConnections()
        self.outbox = outbox
        self.connections = connections
        reader = Reader.Model(urlSession: session)
        copiedCode = CopiedCode(now: now)
        update = Update(now: now)
        self.now = now
        self.calendar = calendar
        self.draftsFolder = draftsFolder
        // `toy` is active from its first frame on, whether or not its terminal is in front, so it always streams.
        servers = ChannelServers(checks ? nil : saves ? saved : address ?? saved, savingTo: saves ? defaults : nil,
                                 session: session, outbox: outbox, connections: connections,
                                 isActive: !connectsAfterFirstFrame, streamsInBackground: !connectsAfterFirstFrame)
        unchecked = checks ? address : nil
        settings = saves ? defaults : nil
        widths = (defaults.dictionary(forKey: Self.widthsKey) as? [String: Int] ?? [:])
            .reduce(into: [:]) { widths, saved in Pane(rawValue: saved.key).map { widths[$0] = saved.value } }
        // A row's inbox replies in the channel's own draft, so its words are in the channel's composer too.
        channelList.inbox.draft = { [unowned self] in self.draft(for: $0) }
    }

    /// Where `toy` keeps what it remembers across launches, or nil for a run that saves nothing.
    @ObservationIgnored private let settings: UserDefaults?

    // MARK: Panes

    /// The panes beside the transcript, which dock where there's room and slide over it as drawers where there isn't.
    enum Pane: String {
        case channelList, overview
    }

    /// The width you dragged each docked pane to, which `Panes` holds back where a terminal is too narrow for it,
    /// and which outlives quitting.
    private(set) var widths: [Pane: Int]
    /// The pane whose edge you're dragging, and its width when you pressed it.
    private(set) var resizing: (pane: Pane, from: Int)?
    private static let widthsKey = "paneWidths"

    /// Follows a drag on a docked pane's edge, `columns` from where it began, from the width the pane had then.
    func resize(_ pane: Pane, from width: Int, by columns: Int) {
        if resizing?.pane != pane { resizing = (pane, width) }
        let from = resizing?.from ?? width
        let range = pane == .channelList ? Panes.listWidths : Panes.overviewWidths
        widths[pane] = min(max(from + (pane == .channelList ? columns : -columns), range.lowerBound), range.upperBound)
    }

    /// Ends a drag on a pane's edge, keeping the width it was left at.
    func endResizing(at width: Int) {
        guard let pane = resizing?.pane else { return }
        resizing = nil
        widths[pane] = width
        settings?.set(Dictionary(uniqueKeysWithValues: widths.map { ($0.key.rawValue, $0.value) }), forKey: Self.widthsKey)
    }

    /// Where drafts save when it isn't `toy`'s own folder, and the drafts made there this run.
    @ObservationIgnored private let draftsFolder: URL?
    @ObservationIgnored private var drafts: [String: ComposerDraft] = [:]

    /// The channel's draft, which saves as you type and outlives quitting: in `toy`'s own folder, as the Apple apps
    /// keep theirs, or in the folder `TOY_DATA` or a test names.
    private func draft(for store: ChannelStore) -> ComposerDraft {
        let isReadable: @MainActor (Data) -> Bool = {
            CGImageSourceCreateWithData($0 as CFData, nil).map { CGImageSourceGetCount($0) > 0 } ?? false
        }
        guard let draftsFolder else {
            return .shared(serverURL: store.api.baseURL, channelID: store.id, imageIsReadable: isReadable)
        }
        let key = ComposerDraft.storageKey(serverURL: store.api.baseURL, channelID: store.id)
        if let draft = drafts[key] { return draft }
        let draft = ComposerDraft(fileURL: draftsFolder.appending(path: "\(key).json"), imageIsReadable: isReadable)
        drafts[key] = draft
        return draft
    }

    /// The parts of `toy` that take the keyboard.
    enum Focused: Hashable {
        case channelList
        case channelListFilter
        /// Browsing the transcript, on a message.
        case transcript
        /// Find's field, where the presence row was.
        case find
        case overview
        case reader
        /// The viewer, over everything above the status bar.
        case viewer
        /// A channel's inbox beside the list, pinned open, with the keyboard in its reply.
        case inbox
        /// The messages in a channel's inbox, moving among them.
        case inboxMessages
        /// The palette's field, or the keys panel.
        case palette
        /// A form or a question that manages a channel.
        case management
        /// The composer's field.
        case composer
    }

    /// The open channel's server.
    var openCatalog: ChannelCatalogStore? { openChannel.flatMap { servers.catalogs.first(at: $0.serverURL) } }

    /// The open channel, as its server's list has it.
    var openListedChannel: Channel? { openChannel.flatMap { servers.catalogs.listed($0) } }

    /// The pane that's out as a drawer, which only matters at widths where it doesn't dock. One at a time.
    var drawer: Pane?

    /// What had the keyboard before each surface took it: Find, the overview, the reader, the palette or a form,
    /// which each give it back to when they let go.
    @ObservationIgnored private var keyboardBefore: [Focused: Focused] = [:]

    /// Gives `surface` the keyboard, keeping what had it to give it back to.
    func give(_ surface: Focused) {
        guard focus.current != surface else { return }
        keyboardBefore[surface] = focus.current
        focus.current = surface
    }

    /// Gives the keyboard back from `surface` to what had it before, or to `fallback`, if `surface` has it, and
    /// returns where it went. Going back to the channel list brings its drawer back out where it doesn't dock.
    @discardableResult
    func giveBack(from surface: Focused, or fallback: Focused = .transcript) -> Focused? {
        let before = keyboardBefore.removeValue(forKey: surface) ?? fallback
        guard focus.current == surface else { return nil }
        focus.current = before
        if before == .channelList || before == .channelListFilter { drawer = .channelList }
        return before
    }

    /// Brings the pane with the keyboard out as a drawer once it no longer docks, as `list` and `overview` say.
    func undock(list: Bool, overview: Bool) {
        switch focus.current {
        case .channelList?, .channelListFilter?: if !list { drawer = .channelList }
        case .overview?: if !overview, transcript != nil { drawer = .overview }
        default: break
        }
    }

    /// ← and →, or `h` and `l`, which move the keyboard between the channel list, the messages and the overview in the
    /// order they sit on screen, by `step`: -1 toward the list and 1 toward the overview. From an empty composer the
    /// arrows go where they go from the messages. The arrow toward a drawer
    /// slides it in with the keyboard, and the arrow back slides it out. A docked pane you've hidden stays hidden, so
    /// the arrow toward it does nothing, and nothing lies past the list or the overview.
    @discardableResult
    func moveAcrossPanes(by step: Int, panes: Panes) -> Bool {
        switch (focus.current, step) {
        case (.channelList?, 1):
            guard let transcript else { return false }
            if drawer == .channelList { drawer = nil }
            focus.current = .transcript
            transcript.resumeBrowsing()
        case (.overview?, -1):
            keyboardBefore[.overview] = .transcript
            overview.leave(app: self)
        case (.transcript?, -1), (.composer?, -1):
            guard reaches(.channelList, panes: panes) else { return false }
            transcript?.stopBrowsing()
            if !panes.isChannelListDocked { drawer = .channelList }
            if let openChannel { channelList.show(openChannel) }
            focus.current = .channelList
        case (.transcript?, 1), (.composer?, 1):
            guard reaches(.overview, panes: panes) else { return false }
            transcript?.stopBrowsing()
            overview.enter(isDocked: panes.isOverviewDocked, app: self)
        default: return false
        }
        return true
    }

    /// Whether ← or → reaches `pane`: it's a drawer, which slides in, or it's docked and showing.
    func reaches(_ pane: Pane, panes: Panes) -> Bool {
        switch pane {
        case .channelList: !panes.isChannelListDocked || !channelList.isHiddenWhenDocked
        case .overview: transcript != nil && (!panes.isOverviewDocked || !overview.isHiddenWhenDocked)
        }
    }

    /// Slides the drawer that's out back in, giving back the keyboard it had, as Find, the reader and the palette
    /// do before they take over.
    func closeDrawer() {
        switch drawer {
        case .overview?: giveBack(from: .overview)
        case .channelList? where [.channelList, .channelListFilter].contains(focus.current) && composer != nil:
            focus.current = .composer
        default: break
        }
        drawer = nil
    }

    public var body: some View {
        Shell(app: self).task { self.servers.isActive = true }
    }

    /// Shows a channel, holding its store connected while it's on screen, as a window does in the Apple apps.
    /// Its transcript reads it through its newest message while it shows, as the Apple apps' window does.
    func open(_ target: ChannelTarget) {
        guard target != openChannel, let catalog = servers.catalogs.first(at: target.serverURL) else { return }
        if let previous = openChannel, let store = servers.catalogs.first(at: previous.serverURL)?.existingChannel(id: previous.channelID) {
            connections.release(store)
        }
        let store = catalog.channel(id: target.channelID)
        connections.hold(store)
        openChannel = target
        if transcript?.find.isPresented == true {
            transcript?.stopFinding()
            giveBack(from: .find, or: .channelList)
        }
        reader.close(app: self)
        viewer.close(app: self)
        let transcript = ChannelTranscript.Model(store: store, now: now, calendar: calendar, copiedCode: copiedCode)
        let composer = Composer.Model(store: store, draft: draft(for: store))
        // The chip you choose, by its number or a click, shows in the transcript until your reply arrives.
        composer.chose = { [weak transcript] in transcript?.choose($0) }
        self.transcript = transcript
        self.composer = composer
        channelList.show(target)
        overview.visit(target)
        palette.visit(target)
    }

    /// ⌃F: Find in the open channel, closing a drawer first so nothing covers it. It has the keyboard until Esc
    /// leaves you browsing on its current match, or gives the keyboard back without one.
    func startFinding() {
        guard let transcript, !transcript.find.isPresented else { return }
        reader.close(app: self)
        closeDrawer()
        transcript.startFinding()
        give(.find)
    }

    /// ⌃R: browses on the open request, closing Find, the reader or a drawer first so nothing covers it.
    func browseRequest() {
        guard let sequence = transcript?.store.requestSequence else { return }
        browse(at: sequence)
    }

    /// Browses the open channel on the message at `sequence`, paging back to it if it's older than what's loaded,
    /// closing Find, the reader or a drawer first so nothing covers it.
    func browse(at sequence: Int) {
        guard let transcript else { return }
        if transcript.find.isPresented { stopFinding() }
        reader.close(app: self)
        closeDrawer()
        focus.current = .transcript
        transcript.browse(at: sequence)
    }

    func stopFinding() {
        // Esc leaves you browsing on Find's match, and otherwise gives the keyboard back.
        if transcript?.stopFinding() == true {
            keyboardBefore[.find] = nil
            focus.current = .transcript
        } else {
            giveBack(from: .find)
        }
    }

    /// Opens the channel that needs you most once the server `toy` connected through has its channels: the
    /// newest request waiting on you, or else the first channel in the list. The composer takes the keyboard, so a
    /// digit answers the request at once, and the list stays out of the way until ⌃B. With no channel to open, the
    /// list has the keyboard. A restart into a new version opens the channel it was on, `restored`, once its server
    /// is in the list.
    func land(on restored: ChannelTarget? = nil) async {
        await live(within: .seconds(10))
        guard openChannel == nil else { return }
        if let restored, await catalog(for: restored, within: .seconds(10)) {
            open(restored)
            focus.current = .composer
            return
        }
        let waiting = servers.catalogs.waitingRequests().first { $0.channel.group != .archived }?.target
        let first = ChannelList.sections(servers, open: nil).lazy.compactMap { $0.groups?.first?.rows.first?.target }.first
        guard let target = waiting ?? first else { return drawer = .channelList }
        open(target)
        if focus.current == .channelList { focus.current = .composer }
    }

    /// Checks the launch address that isn't the saved server's, which opens and saves it once a server
    /// answers there. A failure throws and leaves the saved server as it was.
    func connect() async throws {
        guard let address = unchecked else { return }
        unchecked = nil
        _ = try await servers.connect(address)
    }

    /// Waits until `target`'s server is in the list, as a peer joins it once it answers, for at most `limit`, and
    /// returns whether it is.
    private func catalog(for target: ChannelTarget, within limit: Duration) async -> Bool {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.listed(target.serverURL) }
            group.addTask { try? await Task.sleep(for: limit) }
            await group.next()
            group.cancelAll()
        }
        return servers.catalogs.first(at: target.serverURL) != nil
    }

    /// Returns once the server at `serverURL` is in the list.
    private func listed(_ serverURL: String) async {
        let servers = servers
        for await isListed in Observations({ servers.catalogs.first(at: serverURL) != nil }) where isListed { return }
    }

    /// Waits until the server `toy` connected through has answered with its channels and its name, or
    /// has failed, for at most `limit`.
    func live(within limit: Duration) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.settled() }
            group.addTask { try? await Task.sleep(for: limit) }
            // Whichever ends first ends the other.
            await group.next()
            group.cancelAll()
        }
    }

    /// Returns once the server `toy` connected through has answered with its channels and its name, or has failed.
    private func settled() async {
        let servers = servers
        let settled = Observations {
            guard let first = servers.catalogs.first else { return true }
            return first.phase.failure != nil || first.phase == .connected && first.update.release != nil
        }
        for await isSettled in settled where isSettled { return }
    }
}

extension ChannelCatalogStore {
    /// The open channel's ID when it's on this server, which is all the Apple apps' listing needs of it.
    func openChannelIDs(_ open: ChannelTarget?) -> Set<String> {
        guard let open, open.serverURL == ChannelTarget.normalizedServer(api.baseURL) else { return [] }
        return [open.channelID]
    }
}
