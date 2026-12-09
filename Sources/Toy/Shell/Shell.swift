import Starling
import ToyBoxKit

/// The frame around a channel: the top bar, the channel list docked beside the transcript or sliding over it as a
/// drawer, and the status bar. ⌃B hides the list and brings it back.
struct Shell: View {
    let app: ToyApp

    @Environment(\.size) private var size
    @Environment(\.theme) private var theme
    @Environment(\.copy) private var copy

    var body: some View {
        let panes = Panes(columns: size.columns)
        let list = app.channelList
        VStack(alignment: .leading, spacing: 0) {
            TopBar(app: app)
            if panes.isChannelListDocked {
                HStack(alignment: .top, spacing: 0) {
                    if !list.isHiddenWhenDocked { ChannelList(app: app, width: panes.channelList, isDrawer: false) }
                    transcript
                }
            } else {
                transcript.drawer(isPresented: list.isOpenAsDrawer, edge: .leading, width: panes.channelList,
                                  onDismiss: { list.isOpenAsDrawer = false }) {
                    ChannelList(app: app, width: panes.channelList, isDrawer: true)
                }
            }
            StatusBar(app: app)
        }
        .onKeyPress { key in
            switch key {
            case Key("b", .control): list.toggle(isDocked: panes.isChannelListDocked, app: app)
            case Key(.pageUp): app.transcript?.scroll(byPages: -1)
            case Key(.pageDown): app.transcript?.scroll(byPages: 1)
            case Key("j", .control): app.transcript?.scrollToEnd()
            case Key(.function(2)): app.transcript?.switchFilter()
            case Key("f", .control): app.startFinding()
            case Key(.up, .alt): app.channelList.openAdjacent(.previous, app: app)
            case Key(.down, .alt): app.channelList.openAdjacent(.next, app: app)
            case Key("n", .alt): app.channelList.openNextNeedingYou(app: app)
            default: return .ignored
            }
            return .handled
        }
    }

    /// The open channel's transcript, which browsing gives the keyboard, with presence under it. Each keeps two
    /// columns of margin at each side, or one where the transcript is narrower than 70.
    private var transcript: some View {
        let columns = size.columns - (Panes(columns: size.columns).isChannelListDocked && !app.channelList.isHiddenWhenDocked
            ? Panes(columns: size.columns).channelList : 0)
        let accent = theme.accent(app.openChannel.flatMap { app.servers.catalogs.first(at: $0.serverURL)?.accentColor })
        return VStack(spacing: 0) {
            if let transcript = app.transcript {
                // A row under the top bar, so a message scrolled half out of view isn't clipped against it.
                ChannelTranscript(model: transcript, accent: accent).padding(.top, 1)
                    .focused(app.focus, equals: .transcript)
                    .onKeyPress { key in
                        if transcript.press(key, copy: copy) == .handled { return .handled }
                        guard key == Key(.escape) else { return .ignored }
                        transcript.stopBrowsing()
                        app.focus.current = .channelList
                        app.channelList.isOpenAsDrawer = true
                        return .handled
                    }
                if let field = transcript.findField {
                    FindField(model: transcript, field: field, focus: app.focus, isCompact: columns < 70,
                              close: { app.stopFinding() })
                } else {
                    Presence(store: transcript.store, isCompact: columns < 70).padding(.horizontal, columns < 70 ? 1 : 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
