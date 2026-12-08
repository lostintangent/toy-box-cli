import Starling
import ToyBoxKit

/// The frame around a channel: the top bar, the channel list beside the transcript, and the status bar.
struct Shell: View {
    let app: ToyApp

    @Environment(\.size) private var size

    var body: some View {
        let panes = Panes(columns: size.columns)
        VStack(alignment: .leading, spacing: 0) {
            TopBar(app: app)
            HStack(alignment: .top, spacing: 0) {
                ChannelList(app: app, width: panes.channelList)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            StatusBar(app: app)
        }
        .onKeyPress { key in
            switch key {
            case Key(.up, .alt): app.channelList.openAdjacent(.previous, app: app)
            case Key(.down, .alt): app.channelList.openAdjacent(.next, app: app)
            case Key("n", .alt): app.channelList.openNextNeedingYou(app: app)
            default: return .ignored
            }
            return .handled
        }
    }
}
