import Starling
import ToyBoxClient
import ToyBoxKit

/// The top bar: the open channel's tile, name and purpose, then what needs you and who's working across every
/// server. While the transcript shows only your messages, "⇄ Your Messages" takes the purpose's place. Under 70
/// columns the purpose goes and the totals keep only their numbers. Under 25 rows the status bar takes the totals.
struct TopBar: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        let channel = app.openChannel.flatMap { app.servers.catalogs.listed($0) }
        let isCompact = size.columns < 70
        HStack(spacing: 0) {
            Text(" ")
            if let channel {
                Tile(channel, picture: app.openChannel.flatMap { app.servers.catalogs.first(at: $0.serverURL) }
                    .flatMap { Tile.Picture(channel, api: $0.api) })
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
            Totals(app.servers, open: app.openChannel, isCompact: isCompact).layoutPriority(2)
            Text(" ")
        }
        .background(theme.panel)
    }
}

extension TopBar {
    /// What needs you and who's working, across every server: `? 2 need you` in amber, then a spinner and
    /// `4 working`, or only their numbers when compact. A total of zero leaves its part out, so a quiet day shows
    /// nothing. Archived channels keep working and asking, but the totals leave them out, as every summary of the
    /// list does.
    struct Totals: View {
        /// The channels waiting for your reply. One whose reply is on its way no longer counts.
        let waiting: Int
        /// The agents working now.
        let working: Int
        /// Only the numbers, as under 70 columns and in the status bar.
        var isCompact = false

        @Environment(\.theme) private var theme

        var body: some View {
            HStack(spacing: 0) {
                if waiting > 0 {
                    Text("\(Text("? \(waiting)").bold())\(isCompact ? "" : waiting == 1 ? " needs you" : " need you")")
                        .foregroundStyle(theme.waiting).lineLimit(1)
                }
                if working > 0 {
                    Text(waiting > 0 ? "  " : "")
                    ProgressView().foregroundStyle(theme.secondary)
                    Text(" \(working)\(isCompact ? "" : " working")").foregroundStyle(theme.secondary).lineLimit(1)
                }
            }
        }

        /// The columns the compact totals take.
        var compactColumns: Int {
            (waiting > 0 ? 2 + String(waiting).count : 0) + (working > 0 ? (waiting > 0 ? 2 : 0) + 2 + String(working).count : 0)
        }

        init(_ servers: ChannelServers, open: ChannelTarget?, isCompact: Bool = false) {
            self.isCompact = isCompact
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
