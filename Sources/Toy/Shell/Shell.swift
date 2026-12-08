import Starling
import ToyBoxKit

/// The frame around a channel: the top bar, the channel list docked beside the transcript or sliding over it as a
/// drawer, and the status bar. ⌃B hides the list and brings it back.
struct Shell: View {
    let app: ToyApp

    @Environment(\.size) private var size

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
            case Key(.up, .alt): app.channelList.openAdjacent(.previous, app: app)
            case Key(.down, .alt): app.channelList.openAdjacent(.next, app: app)
            case Key("n", .alt): app.channelList.openNextNeedingYou(app: app)
            default: return .ignored
            }
            return .handled
        }
    }

    /// Where the open channel's transcript goes.
    private var transcript: some View {
        EmptyView().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
