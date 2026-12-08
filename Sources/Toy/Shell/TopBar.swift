import ToyBoxClient
import ToyBoxKit

/// The top bar: the open channel's place, and what needs you and who's working across every server.
struct TopBar {
    /// The channels waiting for your reply. One whose reply is on its way no longer counts.
    let waiting: Int
    /// The agents working now.
    let working: Int

    /// Archived channels keep working and asking, but the totals leave them out, as every summary of
    /// the list does.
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
