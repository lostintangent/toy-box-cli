import Starling
import ToyBoxClient
import ToyBoxKit

/// The top bar: the open channel's tile, name and purpose, then what needs you and who's working across every
/// server. While the transcript shows only your messages, "⇄ Your Messages" takes the purpose's place. A total of
/// zero leaves its part out, so a quiet day shows a bare bar. Under 70 columns the purpose goes and the totals keep
/// only their numbers.
struct TopBar: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        let totals = Totals(app.servers, open: app.openChannel)
        let channel = app.openChannel.flatMap { app.servers.catalogs.listed($0) }
        let isCompact = size.columns < 70
        HStack(spacing: 0) {
            Text(" ")
            if let channel {
                Tile(channel)
                Text(" ")
                Text(channel.name).bold().lineLimit(1).truncationMode(.tail).layoutPriority(1)
                if app.transcript?.filter == .yours {
                    Text("  \(Text("⇄").foregroundStyle(theme.secondary)) Your Messages").lineLimit(1).truncationMode(.tail)
                } else if !isCompact, let purpose = channel.purposePreview {
                    Text("  ")
                    Text(purpose).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer(minLength: 2)
            if totals.waiting > 0 {
                Text("\(Text("? \(totals.waiting)").bold())\(isCompact ? "" : totals.waiting == 1 ? " needs you" : " need you")")
                    .foregroundStyle(theme.waiting).lineLimit(1).layoutPriority(2)
            }
            if totals.working > 0 {
                Text(totals.waiting > 0 ? "  " : "")
                ProgressView().foregroundStyle(theme.secondary)
                Text(" \(totals.working)\(isCompact ? "" : " working")").foregroundStyle(theme.secondary).lineLimit(1)
                    .layoutPriority(2)
            }
            Text(" ")
        }
        .background(theme.panel)
    }
}

extension TopBar {
    /// What needs you and who's working, across every server. Archived channels keep working and asking, but
    /// the totals leave them out, as every summary of the list does.
    struct Totals {
        /// The channels waiting for your reply. One whose reply is on its way no longer counts.
        let waiting: Int
        /// The agents working now.
        let working: Int

        init(_ servers: ChannelServers, open: ChannelTarget?) {
            var waiting = 0
            var working = 0
            for catalog in servers.shown {
                let openChannelIDs = catalog.openChannelIDs(open)
                waiting += catalog.waitingRequests(openChannelIDs: openChannelIDs).count { $0.channel.group != .archived }
                guard !catalog.working.isEmpty else { continue }
                let listing = ChannelListing(catalog: catalog, openChannelIDs: openChannelIDs)
                for channel in catalog.channels where channel.group != .archived {
                    working += listing.working(channel, agents: listing.agents(channel)).count
                }
            }
            self.waiting = waiting
            self.working = working
        }
    }
}
